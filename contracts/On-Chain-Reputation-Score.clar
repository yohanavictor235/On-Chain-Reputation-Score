(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_INVALID_SCORE (err u101))
(define-constant ERR_ALREADY_RATED (err u102))
(define-constant ERR_SELF_RATING (err u103))
(define-constant ERR_INSUFFICIENT_STAKE (err u104))
(define-constant ERR_INVALID_CATEGORY (err u105))
(define-constant ERR_USER_NOT_FOUND (err u106))
(define-constant MAX_STREAK_BONUS u500)
(define-constant STREAK_DECAY_DAYS u7)
(define-constant CONSISTENCY_THRESHOLD u3)

(define-constant BADGE_FIRST_RATING u1)
(define-constant BADGE_CATEGORY_EXPERT u2)
(define-constant BADGE_STREAK_WARRIOR u3)
(define-constant BADGE_HIGH_STAKER u4)
(define-constant BADGE_COMMUNITY_LEADER u5)
(define-constant BADGE_PERFECT_SCORE u6)
(define-constant BADGE_VETERAN u7)
(define-constant BADGE_MENTOR u8)

(define-constant EXPERT_THRESHOLD u90)
(define-constant HIGH_STAKE_THRESHOLD u5000000)
(define-constant LEADER_RATING_COUNT u100)
(define-constant VETERAN_DAYS u365)
(define-constant MENTOR_RATINGS_GIVEN u50)

(define-constant MIN_STAKE u1000000)
(define-constant MAX_SCORE u100)
(define-constant DECAY_RATE u5)
(define-constant REWARD_MULTIPLIER u10)

(define-data-var total-users uint u0)
(define-data-var reward-pool uint u0)

(define-map user-profiles
  principal
  {
    total-score: uint,
    rating-count: uint,
    stake-amount: uint,
    last-activity: uint,
    is-verified: bool,
    reputation-level: uint
  }
)

(define-map category-scores
  { user: principal, category: (string-ascii 20) }
  {
    score: uint,
    count: uint,
    last-updated: uint
  }
)

(define-map ratings
  { rater: principal, ratee: principal, category: (string-ascii 20) }
  {
    score: uint,
    timestamp: uint,
    stake-used: uint
  }
)

(define-map authorized-raters
  principal
  bool
)

(define-map category-weights
  (string-ascii 20)
  uint
)

(define-public (initialize-user (stake-amount uint))
  (let
    (
      (caller tx-sender)
      (current-block stacks-block-height)
    )
    (asserts! (>= stake-amount MIN_STAKE) ERR_INSUFFICIENT_STAKE)
    (asserts! (is-none (map-get? user-profiles caller)) ERR_ALREADY_RATED)
    
    (try! (stx-transfer? stake-amount caller (as-contract tx-sender)))
    
    (map-set user-profiles caller {
      total-score: u50,
      rating-count: u0,
      stake-amount: stake-amount,
      last-activity: current-block,
      is-verified: false,
      reputation-level: u1
    })
    
    (var-set total-users (+ (var-get total-users) u1))
    (ok true)
  )
)

(define-public (rate-user (ratee principal) (category (string-ascii 20)) (score uint))
  (let
    (
      (rater tx-sender)
      (current-block stacks-block-height)
      (rater-profile (unwrap! (map-get? user-profiles rater) ERR_USER_NOT_FOUND))
      (ratee-profile (unwrap! (map-get? user-profiles ratee) ERR_USER_NOT_FOUND))
      (rating-key { rater: rater, ratee: ratee, category: category })
      (category-key { user: ratee, category: category })
      (existing-rating (map-get? ratings rating-key))
      (existing-category (default-to { score: u0, count: u0, last-updated: u0 } (map-get? category-scores category-key)))
      (stake-to-use (/ (get stake-amount rater-profile) u10))
    )
    
    (asserts! (not (is-eq rater ratee)) ERR_SELF_RATING)
    (asserts! (and (> score u0) (<= score MAX_SCORE)) ERR_INVALID_SCORE)
    (asserts! (is-none existing-rating) ERR_ALREADY_RATED)
    (asserts! (> (get stake-amount rater-profile) u0) ERR_INSUFFICIENT_STAKE)
    
    (map-set ratings rating-key {
      score: score,
      timestamp: current-block,
      stake-used: stake-to-use
    })
    
    (map-set category-scores category-key {
      score: (/ (+ (* (get score existing-category) (get count existing-category)) score) 
                (+ (get count existing-category) u1)),
      count: (+ (get count existing-category) u1),
      last-updated: current-block
    })
    
    (let
      (
        (new-total-score (calculate-weighted-score ratee))
        (new-rating-count (+ (get rating-count ratee-profile) u1))
        (new-reputation-level (calculate-reputation-level new-total-score new-rating-count))
      )
      
      (map-set user-profiles ratee (merge ratee-profile {
        total-score: new-total-score,
        rating-count: new-rating-count,
        last-activity: current-block,
        reputation-level: new-reputation-level
      }))
      
      (map-set user-profiles rater (merge rater-profile {
        stake-amount: (- (get stake-amount rater-profile) stake-to-use),
        last-activity: current-block
      }))
    )
    
    (ok true)
  )
)

(define-public (add-stake (amount uint))
  (let
    (
      (caller tx-sender)
      (user-profile (unwrap! (map-get? user-profiles caller) ERR_USER_NOT_FOUND))
    )
    
    (try! (stx-transfer? amount caller (as-contract tx-sender)))
    
    (map-set user-profiles caller (merge user-profile {
      stake-amount: (+ (get stake-amount user-profile) amount),
      last-activity: stacks-block-height
    }))
    
    (ok true)
  )
)

(define-public (withdraw-stake (amount uint))
  (let
    (
      (caller tx-sender)
      (user-profile (unwrap! (map-get? user-profiles caller) ERR_USER_NOT_FOUND))
      (available-stake (get stake-amount user-profile))
    )
    
    (asserts! (>= available-stake amount) ERR_INSUFFICIENT_STAKE)
    (asserts! (>= (- available-stake amount) MIN_STAKE) ERR_INSUFFICIENT_STAKE)
    
    (try! (as-contract (stx-transfer? amount tx-sender caller)))
    
    (map-set user-profiles caller (merge user-profile {
      stake-amount: (- available-stake amount),
      last-activity: stacks-block-height
    }))
    
    (ok true)
  )
)

(define-public (verify-user (user principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (let
      (
        (user-profile (unwrap! (map-get? user-profiles user) ERR_USER_NOT_FOUND))
      )
      
      (map-set user-profiles user (merge user-profile {
        is-verified: true,
        last-activity: stacks-block-height
      }))
      
      (ok true)
    )
  )
)

(define-public (set-category-weight (category (string-ascii 20)) (weight uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (map-set category-weights category weight)
    (ok true)
  )
)

(define-public (authorize-rater (rater principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (map-set authorized-raters rater true)
    (ok true)
  )
)

(define-public (claim-rewards)
  (let
    (
      (caller tx-sender)
      (user-profile (unwrap! (map-get? user-profiles caller) ERR_USER_NOT_FOUND))
      (reward-amount (calculate-reward-amount caller))
    )
    
    (asserts! (> reward-amount u0) ERR_INSUFFICIENT_STAKE)
    (asserts! (>= (var-get reward-pool) reward-amount) ERR_INSUFFICIENT_STAKE)
    
    (try! (as-contract (stx-transfer? reward-amount tx-sender caller)))
    (var-set reward-pool (- (var-get reward-pool) reward-amount))
    
    (map-set user-profiles caller (merge user-profile {
      last-activity: stacks-block-height
    }))
    
    (ok reward-amount)
  )
)

(define-private (calculate-weighted-score (user principal))
  (let
    (
      (dao-score (default-to u0 (get score (map-get? category-scores { user: user, category: "dao" }))))
      (defi-score (default-to u0 (get score (map-get? category-scores { user: user, category: "defi" }))))
      (marketplace-score (default-to u0 (get score (map-get? category-scores { user: user, category: "marketplace" }))))
      (governance-score (default-to u0 (get score (map-get? category-scores { user: user, category: "governance" }))))
    )
    
    (/ (+ (* dao-score u25) (* defi-score u30) (* marketplace-score u25) (* governance-score u20)) u100)
  )
)

(define-private (calculate-reputation-level (total-score uint) (rating-count uint))
  (if (and (>= total-score u80) (>= rating-count u50))
    u5
    (if (and (>= total-score u70) (>= rating-count u30))
      u4
      (if (and (>= total-score u60) (>= rating-count u15))
        u3
        (if (and (>= total-score u50) (>= rating-count u5))
          u2
          u1
        )
      )
    )
  )
)

(define-private (calculate-reward-amount (user principal))
  (let
    (
      (user-profile (unwrap-panic (map-get? user-profiles user)))
      (base-reward (* (get total-score user-profile) REWARD_MULTIPLIER))
      (level-bonus (* (get reputation-level user-profile) u100))
      (verification-bonus (if (get is-verified user-profile) u500 u0))
    )
    
    (+ base-reward level-bonus verification-bonus)
  )
)

(define-read-only (get-user-profile (user principal))
  (map-get? user-profiles user)
)

(define-read-only (get-category-score (user principal) (category (string-ascii 20)))
  (map-get? category-scores { user: user, category: category })
)

(define-read-only (get-rating (rater principal) (ratee principal) (category (string-ascii 20)))
  (map-get? ratings { rater: rater, ratee: ratee, category: category })
)

(define-read-only (get-total-users)
  (var-get total-users)
)

(define-read-only (get-reward-pool)
  (var-get reward-pool)
)

(define-read-only (is-authorized-rater (rater principal))
  (default-to false (map-get? authorized-raters rater))
)

(define-read-only (get-category-weight (category (string-ascii 20)))
  (default-to u25 (map-get? category-weights category))
)


(define-map user-streaks
  principal
  {
    current-streak: uint,
    longest-streak: uint,
    last-activity-day: uint,
    consistency-score: uint,
    streak-rewards-claimed: uint
  }
)

(define-public (update-user-streak (user principal))
  (let
    (
      (current-day (/ stacks-block-height u144))
      (existing-streak (default-to 
        { current-streak: u0, longest-streak: u0, last-activity-day: u0, 
          consistency-score: u0, streak-rewards-claimed: u0 } 
        (map-get? user-streaks user)))
      (days-since-last (- current-day (get last-activity-day existing-streak)))
      (new-streak (if (<= days-since-last u1) 
                    (+ (get current-streak existing-streak) u1) 
                    (if (<= days-since-last STREAK_DECAY_DAYS) 
                      (get current-streak existing-streak) 
                      u1)))
      (new-longest (if (> new-streak (get longest-streak existing-streak)) 
                     new-streak 
                     (get longest-streak existing-streak)))
      (new-consistency (calculate-consistency-score new-streak (get consistency-score existing-streak)))
    )
    
    (map-set user-streaks user {
      current-streak: new-streak,
      longest-streak: new-longest,
      last-activity-day: current-day,
      consistency-score: new-consistency,
      streak-rewards-claimed: (get streak-rewards-claimed existing-streak)
    })
    (ok new-streak)
  )
)

(define-public (claim-streak-rewards)
  (let
    (
      (caller tx-sender)
      (user-streak (unwrap! (map-get? user-streaks caller) ERR_USER_NOT_FOUND))
      (streak-bonus (calculate-streak-bonus (get current-streak user-streak)))
      (consistency-bonus (calculate-consistency-bonus (get consistency-score user-streak)))
      (total-reward (+ streak-bonus consistency-bonus))
    )
    
    (asserts! (> total-reward u0) ERR_INSUFFICIENT_STAKE)
    (asserts! (>= (var-get reward-pool) total-reward) ERR_INSUFFICIENT_STAKE)
    
    (try! (as-contract (stx-transfer? total-reward tx-sender caller)))
    (var-set reward-pool (- (var-get reward-pool) total-reward))
    
    (map-set user-streaks caller (merge user-streak {
      streak-rewards-claimed: (+ (get streak-rewards-claimed user-streak) total-reward)
    }))
    
    (ok total-reward)
  )
)

(define-private (calculate-streak-bonus (streak uint))
  (if (>= streak u30) 
    MAX_STREAK_BONUS
    (if (>= streak u7) 
      (* streak u10)
      (* streak u5)))
)

(define-private (calculate-consistency-bonus (consistency uint))
  (if (>= consistency u10) 
    u300
    (* consistency u20))
)

(define-private (calculate-consistency-score (current-streak uint) (previous-consistency uint))
  (if (>= current-streak CONSISTENCY_THRESHOLD)
    (+ previous-consistency u1)
    (if (> previous-consistency u0) 
      (- previous-consistency u1) 
      u0))
)

(define-read-only (get-user-streak (user principal))
  (map-get? user-streaks user)
)

(define-read-only (get-streak-multiplier (user principal))
  (let
    (
      (streak-data (map-get? user-streaks user))
    )
    (match streak-data
      streak-info (+ u100 (/ (get current-streak streak-info) u10))
      u100)
  )
)


(define-map user-badges
  { user: principal, badge-id: uint }
  {
    earned-at: uint,
    badge-tier: uint
  }
)

(define-map badge-definitions
  uint
  {
    name: (string-ascii 30),
    description: (string-ascii 100),
    tier: uint
  }
)

(define-public (initialize-badges)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    
    (map-set badge-definitions BADGE_FIRST_RATING {
      name: "First Steps",
      description: "Received your first rating",
      tier: u1
    })
    (map-set badge-definitions BADGE_CATEGORY_EXPERT {
      name: "Category Expert", 
      description: "Achieved 90+ score in any category",
      tier: u3
    })
    (map-set badge-definitions BADGE_STREAK_WARRIOR {
      name: "Streak Warrior",
      description: "Maintained 30+ day activity streak", 
      tier: u2
    })
    (map-set badge-definitions BADGE_HIGH_STAKER {
      name: "High Roller",
      description: "Staked 5+ STX tokens",
      tier: u2
    })
    (map-set badge-definitions BADGE_COMMUNITY_LEADER {
      name: "Community Leader",
      description: "Received 100+ total ratings",
      tier: u4
    })
    (map-set badge-definitions BADGE_PERFECT_SCORE {
      name: "Perfectionist", 
      description: "Achieved perfect 100 score",
      tier: u5
    })
    (map-set badge-definitions BADGE_VETERAN {
      name: "Platform Veteran",
      description: "Active for 365+ days",
      tier: u3
    })
    (map-set badge-definitions BADGE_MENTOR {
      name: "Mentor",
      description: "Given 50+ ratings to others",
      tier: u4
    })
    (ok true)
  )
)

(define-public (check-and-award-badges (user principal))
  (let
    (
      (user-profile (unwrap! (map-get? user-profiles user) ERR_USER_NOT_FOUND))
      (streak-data (map-get? user-streaks user))
      (current-block stacks-block-height)
    )
    
    (if (>= (get rating-count user-profile) u1)
      (begin (unwrap-panic (award-badge user BADGE_FIRST_RATING u1)) true) true)
    
    (if (>= (get stake-amount user-profile) HIGH_STAKE_THRESHOLD)
      (begin (unwrap-panic (award-badge user BADGE_HIGH_STAKER u2)) true) true)
    
    (if (>= (get rating-count user-profile) LEADER_RATING_COUNT)
      (begin (unwrap-panic (award-badge user BADGE_COMMUNITY_LEADER u4)) true) true)
    
    (if (>= (get total-score user-profile) u100)
      (begin (unwrap-panic (award-badge user BADGE_PERFECT_SCORE u5)) true) true)
    
    (match streak-data
      streak-info (if (>= (get current-streak streak-info) u30)
                    (begin (unwrap-panic (award-badge user BADGE_STREAK_WARRIOR u2)) true) true)
      true)
    
    (ok true)
  )
)

(define-private (award-badge (user principal) (badge-id uint) (tier uint))
  (let
    (
      (badge-key { user: user, badge-id: badge-id })
      (existing-badge (map-get? user-badges badge-key))
    )
    
    (if (is-none existing-badge)
      (begin
        (map-set user-badges badge-key {
          earned-at: stacks-block-height,
          badge-tier: tier
        })
        (ok true)
      )
      (ok false)
    )
  )
)

(define-read-only (has-badge (user principal) (badge-id uint))
  (is-some (map-get? user-badges { user: user, badge-id: badge-id }))
)

(define-read-only (get-badge-info (badge-id uint))
  (map-get? badge-definitions badge-id)
)

(define-read-only (get-user-badge-count (user principal))
  (+ (if (has-badge user BADGE_FIRST_RATING) u1 u0)
     (if (has-badge user BADGE_CATEGORY_EXPERT) u1 u0)
     (if (has-badge user BADGE_STREAK_WARRIOR) u1 u0)
     (if (has-badge user BADGE_HIGH_STAKER) u1 u0)
     (if (has-badge user BADGE_COMMUNITY_LEADER) u1 u0)
     (if (has-badge user BADGE_PERFECT_SCORE) u1 u0)
     (if (has-badge user BADGE_VETERAN) u1 u0)
     (if (has-badge user BADGE_MENTOR) u1 u0))
)