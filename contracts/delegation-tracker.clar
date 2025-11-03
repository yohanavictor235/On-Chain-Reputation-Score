(define-constant ERR_UNAUTHORIZED (err u300))
(define-constant ERR_INVALID_PARAMETERS (err u301))
(define-constant ERR_NO_HISTORY (err u302))

(define-map delegation-performance
  principal
  {
    total-delegations-made: uint,
    total-delegations-received: uint,
    active-delegations-made: uint,
    active-delegations-received: uint,
    revoked-delegations-made: uint,
    revoked-delegations-received: uint,
    total-reputation-delegated: uint,
    total-reputation-received: uint
  }
)

(define-map delegation-history
  { user: principal, index: uint }
  {
    counterparty: principal,
    category: (string-ascii 20),
    reputation-amount: uint,
    start-block: uint,
    end-block: uint,
    was-revoked: bool,
    is-delegator: bool
  }
)

(define-map user-history-index
  principal
  uint
)

(define-public (record-delegation-created
  (delegator principal)
  (delegatee principal)
  (category (string-ascii 20))
  (reputation-amount uint)
  (end-block uint))
  (let
    (
      (current-block stacks-block-height)
      (delegator-perf (get-performance delegator))
      (delegatee-perf (get-performance delegatee))
      (delegator-index (default-to u0 (map-get? user-history-index delegator)))
      (delegatee-index (default-to u0 (map-get? user-history-index delegatee)))
    )
    (map-set delegation-performance delegator {
      total-delegations-made: (+ (get total-delegations-made delegator-perf) u1),
      total-delegations-received: (get total-delegations-received delegator-perf),
      active-delegations-made: (+ (get active-delegations-made delegator-perf) u1),
      active-delegations-received: (get active-delegations-received delegator-perf),
      revoked-delegations-made: (get revoked-delegations-made delegator-perf),
      revoked-delegations-received: (get revoked-delegations-received delegator-perf),
      total-reputation-delegated: (+ (get total-reputation-delegated delegator-perf) reputation-amount),
      total-reputation-received: (get total-reputation-received delegator-perf)
    })
    (map-set delegation-performance delegatee {
      total-delegations-made: (get total-delegations-made delegatee-perf),
      total-delegations-received: (+ (get total-delegations-received delegatee-perf) u1),
      active-delegations-made: (get active-delegations-made delegatee-perf),
      active-delegations-received: (+ (get active-delegations-received delegatee-perf) u1),
      revoked-delegations-made: (get revoked-delegations-made delegatee-perf),
      revoked-delegations-received: (get revoked-delegations-received delegatee-perf),
      total-reputation-delegated: (get total-reputation-delegated delegatee-perf),
      total-reputation-received: (+ (get total-reputation-received delegatee-perf) reputation-amount)
    })
    (map-set delegation-history { user: delegator, index: delegator-index } {
      counterparty: delegatee,
      category: category,
      reputation-amount: reputation-amount,
      start-block: current-block,
      end-block: end-block,
      was-revoked: false,
      is-delegator: true
    })
    (map-set delegation-history { user: delegatee, index: delegatee-index } {
      counterparty: delegator,
      category: category,
      reputation-amount: reputation-amount,
      start-block: current-block,
      end-block: end-block,
      was-revoked: false,
      is-delegator: false
    })
    (map-set user-history-index delegator (+ delegator-index u1))
    (map-set user-history-index delegatee (+ delegatee-index u1))
    (ok true)
  )
)

(define-public (record-delegation-revoked (delegator principal) (delegatee principal))
  (let
    (
      (delegator-perf (get-performance delegator))
      (delegatee-perf (get-performance delegatee))
    )
    (map-set delegation-performance delegator {
      total-delegations-made: (get total-delegations-made delegator-perf),
      total-delegations-received: (get total-delegations-received delegator-perf),
      active-delegations-made: (- (get active-delegations-made delegator-perf) u1),
      active-delegations-received: (get active-delegations-received delegator-perf),
      revoked-delegations-made: (+ (get revoked-delegations-made delegator-perf) u1),
      revoked-delegations-received: (get revoked-delegations-received delegator-perf),
      total-reputation-delegated: (get total-reputation-delegated delegator-perf),
      total-reputation-received: (get total-reputation-received delegator-perf)
    })
    (map-set delegation-performance delegatee {
      total-delegations-made: (get total-delegations-made delegatee-perf),
      total-delegations-received: (get total-delegations-received delegatee-perf),
      active-delegations-made: (get active-delegations-made delegatee-perf),
      active-delegations-received: (- (get active-delegations-received delegatee-perf) u1),
      revoked-delegations-made: (get revoked-delegations-made delegatee-perf),
      revoked-delegations-received: (+ (get revoked-delegations-received delegatee-perf) u1),
      total-reputation-delegated: (get total-reputation-delegated delegatee-perf),
      total-reputation-received: (get total-reputation-received delegatee-perf)
    })
    (ok true)
  )
)

(define-private (get-performance (user principal))
  (default-to {
    total-delegations-made: u0,
    total-delegations-received: u0,
    active-delegations-made: u0,
    active-delegations-received: u0,
    revoked-delegations-made: u0,
    revoked-delegations-received: u0,
    total-reputation-delegated: u0,
    total-reputation-received: u0
  } (map-get? delegation-performance user))
)

(define-read-only (get-user-performance (user principal))
  (ok (get-performance user))
)

(define-read-only (get-delegation-history (user principal) (index uint))
  (map-get? delegation-history { user: user, index: index })
)

(define-read-only (get-history-count (user principal))
  (ok (default-to u0 (map-get? user-history-index user)))
)

(define-read-only (calculate-reliability-score (user principal))
  (let
    (
      (perf (get-performance user))
      (total-received (get total-delegations-received perf))
      (revoked-received (get revoked-delegations-received perf))
    )
    (if (is-eq total-received u0)
      (ok u100)
      (ok (/ (* (- total-received revoked-received) u100) total-received))
    )
  )
)