(define-constant ERR_UNAUTHORIZED (err u400))
(define-constant ERR_USER_NOT_FOUND (err u401))
(define-constant ERR_ALREADY_DECAYED (err u402))
(define-constant ERR_INVALID_CONFIG (err u403))

(define-constant BLOCKS_PER_DAY u144)
(define-constant DEFAULT_DECAY_INTERVAL u2880)
(define-constant DEFAULT_DECAY_RATE u3)
(define-constant MAX_DECAY_RATE u10)
(define-constant MIN_REPUTATION_FLOOR u25)

(define-data-var decay-interval uint DEFAULT_DECAY_INTERVAL)
(define-data-var decay-rate uint DEFAULT_DECAY_RATE)
(define-data-var contract-owner principal tx-sender)

(define-map decay-schedule
  principal
  {
    last-decay-block: uint,
    total-decayed-amount: uint,
    decay-count: uint,
    is-exempt: bool
  }
)

(define-map decay-exemptions
  principal
  bool
)

(define-public (apply-decay (user principal))
  (let
    (
      (current-block stacks-block-height)
      (schedule (get-decay-info user))
      (blocks-since-decay (- current-block (get last-decay-block schedule)))
      (intervals-passed (/ blocks-since-decay (var-get decay-interval)))
    )
    (asserts! (> intervals-passed u0) ERR_ALREADY_DECAYED)
    (asserts! (not (get is-exempt schedule)) ERR_UNAUTHORIZED)
    
    (let
      (
        (user-profile (unwrap! (contract-call? .On-Chain-Reputation-Score get-user-profile user) ERR_USER_NOT_FOUND))
        (current-score (get total-score user-profile))
        (decay-amount (calculate-decay-amount current-score intervals-passed))
        (new-score (if (> current-score decay-amount) (- current-score decay-amount) MIN_REPUTATION_FLOOR))
      )
      (map-set decay-schedule user {
        last-decay-block: current-block,
        total-decayed-amount: (+ (get total-decayed-amount schedule) decay-amount),
        decay-count: (+ (get decay-count schedule) intervals-passed),
        is-exempt: false
      })
      (ok { old-score: current-score, new-score: new-score, decay-amount: decay-amount })
    )
  )
)

(define-public (configure-decay (new-interval uint) (new-rate uint))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR_UNAUTHORIZED)
    (asserts! (> new-interval u0) ERR_INVALID_CONFIG)
    (asserts! (<= new-rate MAX_DECAY_RATE) ERR_INVALID_CONFIG)
    (var-set decay-interval new-interval)
    (var-set decay-rate new-rate)
    (ok true)
  )
)

(define-public (grant-decay-exemption (user principal))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR_UNAUTHORIZED)
    (map-set decay-exemptions user true)
    (let ((schedule (get-decay-info user)))
      (map-set decay-schedule user (merge schedule { is-exempt: true }))
    )
    (ok true)
  )
)

(define-private (calculate-decay-amount (score uint) (intervals uint))
  (let ((decay-per-interval (/ (* score (var-get decay-rate)) u100)))
    (* decay-per-interval intervals)
  )
)

(define-private (get-decay-info (user principal))
  (default-to
    { last-decay-block: stacks-block-height, total-decayed-amount: u0, decay-count: u0, is-exempt: false }
    (map-get? decay-schedule user)
  )
)

(define-read-only (get-decay-schedule (user principal))
  (ok (get-decay-info user))
)

(define-read-only (calculate-pending-decay (user principal))
  (let
    (
      (schedule (get-decay-info user))
      (blocks-since (- stacks-block-height (get last-decay-block schedule)))
      (intervals (/ blocks-since (var-get decay-interval)))
    )
    (ok { intervals-passed: intervals, blocks-until-next: (- (var-get decay-interval) (mod blocks-since (var-get decay-interval))) })
  )
)
