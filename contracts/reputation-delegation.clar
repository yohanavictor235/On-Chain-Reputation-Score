(define-constant ERR_UNAUTHORIZED (err u200))
(define-constant ERR_INVALID_DELEGATION (err u201))
(define-constant ERR_DELEGATION_EXISTS (err u202))
(define-constant ERR_DELEGATION_NOT_FOUND (err u203))
(define-constant ERR_DELEGATION_EXPIRED (err u204))
(define-constant ERR_INSUFFICIENT_REPUTATION (err u205))
(define-constant ERR_SELF_DELEGATION (err u206))

(define-constant MIN_DELEGATION_BLOCKS u144)
(define-constant MAX_DELEGATION_BLOCKS u14400)
(define-constant MIN_REPUTATION_TO_DELEGATE u60)
(define-constant MAX_DELEGATION_PERCENTAGE u50)

(define-map delegations
  { delegator: principal, delegatee: principal, category: (string-ascii 20) }
  {
    reputation-amount: uint,
    start-block: uint,
    end-block: uint,
    is-active: bool
  }
)

(define-map delegation-totals
  principal
  { total-delegated-out: uint, total-delegated-in: uint }
)

(define-public (delegate-reputation 
  (delegatee principal) 
  (category (string-ascii 20)) 
  (reputation-amount uint) 
  (duration-blocks uint))
  (let
    (
      (delegator tx-sender)
      (current-block stacks-block-height)
      (delegation-key { delegator: delegator, delegatee: delegatee, category: category })
      (existing-delegation (map-get? delegations delegation-key))
      (delegator-totals (default-to { total-delegated-out: u0, total-delegated-in: u0 } 
                          (map-get? delegation-totals delegator)))
      (delegatee-totals (default-to { total-delegated-out: u0, total-delegated-in: u0 } 
                          (map-get? delegation-totals delegatee)))
    )
    
    (asserts! (not (is-eq delegator delegatee)) ERR_SELF_DELEGATION)
    (asserts! (is-none existing-delegation) ERR_DELEGATION_EXISTS)
    (asserts! (and (>= duration-blocks MIN_DELEGATION_BLOCKS) 
                   (<= duration-blocks MAX_DELEGATION_BLOCKS)) ERR_INVALID_DELEGATION)
    (asserts! (>= reputation-amount u10) ERR_INVALID_DELEGATION)
    (asserts! (<= reputation-amount u100) ERR_INVALID_DELEGATION)
    
    (let
      (
        (delegator-category-score (get-delegator-category-score delegator category))
        (max-delegatable (/ (* delegator-category-score MAX_DELEGATION_PERCENTAGE) u100))
      )
      
      (asserts! (>= delegator-category-score MIN_REPUTATION_TO_DELEGATE) ERR_INSUFFICIENT_REPUTATION)
      (asserts! (<= reputation-amount max-delegatable) ERR_INVALID_DELEGATION)
      
      (map-set delegations delegation-key {
        reputation-amount: reputation-amount,
        start-block: current-block,
        end-block: (+ current-block duration-blocks),
        is-active: true
      })
      
      (map-set delegation-totals delegator {
        total-delegated-out: (+ (get total-delegated-out delegator-totals) reputation-amount),
        total-delegated-in: (get total-delegated-in delegator-totals)
      })
      
      (map-set delegation-totals delegatee {
        total-delegated-out: (get total-delegated-out delegatee-totals),
        total-delegated-in: (+ (get total-delegated-in delegatee-totals) reputation-amount)
      })
      
      (ok true)
    )
  )
)

(define-public (revoke-delegation (delegatee principal) (category (string-ascii 20)))
  (let
    (
      (delegator tx-sender)
      (delegation-key { delegator: delegator, delegatee: delegatee, category: category })
      (delegation (unwrap! (map-get? delegations delegation-key) ERR_DELEGATION_NOT_FOUND))
    )
    
    (asserts! (get is-active delegation) ERR_DELEGATION_NOT_FOUND)
    
    (map-set delegations delegation-key (merge delegation { is-active: false }))
    
    (let
      (
        (delegator-totals (unwrap-panic (map-get? delegation-totals delegator)))
        (delegatee-totals (unwrap-panic (map-get? delegation-totals delegatee)))
        (reputation-amount (get reputation-amount delegation))
      )
      
      (map-set delegation-totals delegator {
        total-delegated-out: (- (get total-delegated-out delegator-totals) reputation-amount),
        total-delegated-in: (get total-delegated-in delegator-totals)
      })
      
      (map-set delegation-totals delegatee {
        total-delegated-out: (get total-delegated-out delegatee-totals),
        total-delegated-in: (- (get total-delegated-in delegatee-totals) reputation-amount)
      })
    )
    
    (ok true)
  )
)

(define-private (get-delegator-category-score (user principal) (category (string-ascii 20)))
  (match (contract-call? .On-Chain-Reputation-Score get-category-score user category)
    category-data (get score category-data)
    u50)
)

(define-read-only (get-delegation 
  (delegator principal) 
  (delegatee principal) 
  (category (string-ascii 20)))
  (map-get? delegations { delegator: delegator, delegatee: delegatee, category: category })
)

(define-read-only (get-effective-reputation 
  (user principal) 
  (category (string-ascii 20)))
  (let
    (
      (base-reputation (get-delegator-category-score user category))
      (user-totals (default-to { total-delegated-out: u0, total-delegated-in: u0 } 
                           (map-get? delegation-totals user)))
      (delegated-in (get total-delegated-in user-totals))
      (delegated-out (get total-delegated-out user-totals))
    )
    
    (+ (- base-reputation delegated-out) delegated-in)
  )  
)

(define-read-only (get-delegation-summary (user principal))
  (map-get? delegation-totals user)
)

(define-read-only (is-delegation-active 
  (delegator principal) 
  (delegatee principal) 
  (category (string-ascii 20)))
  (match (map-get? delegations { delegator: delegator, delegatee: delegatee, category: category })
    delegation (and (get is-active delegation) 
                    (< stacks-block-height (get end-block delegation)))
    false)
)
