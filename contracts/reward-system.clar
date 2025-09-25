;; VolunFi Reward System Contract
;; Manages VFI token distribution, staking, and governance for volunteer rewards

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-insufficient-balance (err u201))
(define-constant err-unauthorized (err u202))
(define-constant err-invalid-amount (err u203))
(define-constant err-already-claimed (err u204))
(define-constant err-not-found (err u205))
(define-constant err-insufficient-stake (err u206))

;; Token Constants
(define-constant token-name "VolunFi Token")
(define-constant token-symbol "VFI")
(define-constant token-decimals u6)
(define-constant token-uri (some u"https://volunfi.org/vfi-token"))
(define-constant total-supply u1000000000000) ;; 1 billion VFI with 6 decimals

;; Reward Rate Constants
(define-constant base-reward-rate u10000000) ;; 10 VFI per hour base rate
(define-constant high-impact-multiplier u300) ;; 3x multiplier (300/100)
(define-constant medium-impact-multiplier u200) ;; 2x multiplier (200/100)
(define-constant low-impact-multiplier u150) ;; 1.5x multiplier (150/100)
(define-constant consistency-bonus-rate u5000000) ;; 5 VFI bonus
(define-constant referral-reward u50000000) ;; 50 VFI for referrals

;; Staking Constants
(define-constant min-stake-amount u1000000000) ;; 1000 VFI minimum stake
(define-constant governance-threshold u100000000000) ;; 100,000 VFI for governance participation

;; SIP-010 Token Definition
(define-fungible-token volunfi-token total-supply)

;; Data Variables
(define-data-var rewards-pool uint total-supply)
(define-data-var total-staked uint u0)
(define-data-var proposal-counter uint u0)

;; Data Maps
(define-map volunteer-rewards
  { volunteer-id: uint }
  {
    total-earned: uint,
    total-claimed: uint,
    last-activity: uint,
    consistency-streak: uint,
    impact-level: uint,
    referrals-count: uint
  }
)

(define-map reward-claims
  { volunteer-id: uint, activity-id: uint }
  {
    amount: uint,
    claimed-at: uint,
    claimed: bool
  }
)

(define-map token-balances
  { address: principal }
  { balance: uint }
)

(define-map staking-positions
  { address: principal }
  {
    staked-amount: uint,
    staked-at: uint,
    reward-debt: uint,
    voting-power: uint
  }
)

(define-map governance-proposals
  { proposal-id: uint }
  {
    proposer: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    votes-for: uint,
    votes-against: uint,
    total-votes: uint,
    created-at: uint,
    voting-end: uint,
    executed: bool,
    status: (string-ascii 20)
  }
)

(define-map proposal-votes
  { proposal-id: uint, voter: principal }
  {
    vote: bool, ;; true for yes, false for no
    voting-power: uint,
    voted-at: uint
  }
)

(define-map milestone-rewards
  { volunteer-id: uint, milestone-type: (string-ascii 20) }
  {
    reward-amount: uint,
    achieved-at: uint,
    claimed: bool
  }
)

;; Helper Functions
(define-private (get-balance (address principal))
  (default-to u0 (get balance (map-get? token-balances { address: address })))
)

(define-private (set-balance (address principal) (amount uint))
  (map-set token-balances { address: address } { balance: amount })
)

(define-private (calculate-impact-reward (hours uint) (impact-level uint))
  (let
    (
      (base-reward (* hours base-reward-rate))
      (multiplier (if (is-eq impact-level u3)
                    high-impact-multiplier
                    (if (is-eq impact-level u2)
                      medium-impact-multiplier
                      low-impact-multiplier)))
    )
    (/ (* base-reward multiplier) u100)
  )
)

(define-private (calculate-consistency-bonus (streak uint))
  (if (>= streak u5)
    (* consistency-bonus-rate streak)
    u0
  )
)

;; SIP-010 Token Functions
(define-public (transfer (amount uint) (sender principal) (recipient principal) (memo (optional (buff 34))))
  (begin
    (asserts! (or (is-eq tx-sender sender) (is-eq contract-caller sender)) err-unauthorized)
    (asserts! (>= (get-balance sender) amount) err-insufficient-balance)
    (asserts! (> amount u0) err-invalid-amount)
    
    (set-balance sender (- (get-balance sender) amount))
    (set-balance recipient (+ (get-balance recipient) amount))
    
    (print {action: "transfer", sender: sender, recipient: recipient, amount: amount, memo: memo})
    (ok true)
  )
)

(define-read-only (get-name)
  (ok token-name)
)

(define-read-only (get-symbol)
  (ok token-symbol)
)

(define-read-only (get-decimals)
  (ok token-decimals)
)

(define-read-only (get-balance-of (address principal))
  (ok (get-balance address))
)

(define-read-only (get-total-supply)
  (ok (ft-get-supply volunfi-token))
)

(define-read-only (get-token-uri)
  (ok token-uri)
)

;; Reward Functions

;; Initialize Volunteer Rewards
(define-public (initialize-volunteer-rewards (volunteer-id uint))
  (begin
    (asserts! (is-none (map-get? volunteer-rewards { volunteer-id: volunteer-id })) err-already-claimed)
    
    (map-set volunteer-rewards
      { volunteer-id: volunteer-id }
      {
        total-earned: u0,
        total-claimed: u0,
        last-activity: stacks-block-height,
        consistency-streak: u0,
        impact-level: u1,
        referrals-count: u0
      }
    )
    (ok true)
  )
)

;; Calculate and Assign Reward
(define-public (assign-reward
  (volunteer-id uint)
  (activity-id uint)
  (hours uint)
  (impact-level uint)
)
  (let
    (
      (reward-amount (calculate-impact-reward hours impact-level))
      (current-rewards (default-to
        { total-earned: u0, total-claimed: u0, last-activity: u0, consistency-streak: u0, impact-level: u1, referrals-count: u0 }
        (map-get? volunteer-rewards { volunteer-id: volunteer-id })
      ))
      (consistency-bonus (calculate-consistency-bonus (get consistency-streak current-rewards)))
      (total-reward (+ reward-amount consistency-bonus))
    )
    (asserts! (> hours u0) err-invalid-amount)
    (asserts! (<= impact-level u3) err-invalid-amount)
    (asserts! (is-none (map-get? reward-claims { volunteer-id: volunteer-id, activity-id: activity-id })) err-already-claimed)
    
    ;; Store reward claim
    (map-set reward-claims
      { volunteer-id: volunteer-id, activity-id: activity-id }
      {
        amount: total-reward,
        claimed-at: stacks-block-height,
        claimed: false
      }
    )
    
    ;; Update volunteer rewards
    (map-set volunteer-rewards
      { volunteer-id: volunteer-id }
      (merge current-rewards {
        total-earned: (+ (get total-earned current-rewards) total-reward),
        last-activity: stacks-block-height,
        consistency-streak: (+ (get consistency-streak current-rewards) u1),
        impact-level: impact-level
      })
    )
    
    (ok total-reward)
  )
)

;; Claim Rewards
(define-public (claim-reward (volunteer-id uint) (activity-id uint) (volunteer-address principal))
  (match (map-get? reward-claims { volunteer-id: volunteer-id, activity-id: activity-id })
    claim-data
    (if (get claimed claim-data)
      err-already-claimed
      (let
        (
          (reward-amount (get amount claim-data))
        )
        (asserts! (<= reward-amount (var-get rewards-pool)) err-insufficient-balance)
        
        ;; Mark as claimed
        (map-set reward-claims
          { volunteer-id: volunteer-id, activity-id: activity-id }
          (merge claim-data { claimed: true })
        )
        
        ;; Transfer tokens
        (try! (ft-mint? volunfi-token reward-amount volunteer-address))
        (set-balance volunteer-address (+ (get-balance volunteer-address) reward-amount))
        
        ;; Update rewards pool
        (var-set rewards-pool (- (var-get rewards-pool) reward-amount))
        
        ;; Update volunteer claimed amount
        (match (map-get? volunteer-rewards { volunteer-id: volunteer-id })
          rewards-data
          (map-set volunteer-rewards
            { volunteer-id: volunteer-id }
            (merge rewards-data {
              total-claimed: (+ (get total-claimed rewards-data) reward-amount)
            })
          )
          true
        )
        
        (ok reward-amount)
      )
    )
    err-not-found
  )
)

;; Award Referral Bonus
(define-public (award-referral-bonus (referrer-id uint) (referrer-address principal))
  (let
    (
      (current-rewards (default-to
        { total-earned: u0, total-claimed: u0, last-activity: u0, consistency-streak: u0, impact-level: u1, referrals-count: u0 }
        (map-get? volunteer-rewards { volunteer-id: referrer-id })
      ))
    )
    ;; Update referral count and earned amount
    (map-set volunteer-rewards
      { volunteer-id: referrer-id }
      (merge current-rewards {
        total-earned: (+ (get total-earned current-rewards) referral-reward),
        referrals-count: (+ (get referrals-count current-rewards) u1)
      })
    )
    
    ;; Award tokens directly
    (try! (ft-mint? volunfi-token referral-reward referrer-address))
    (set-balance referrer-address (+ (get-balance referrer-address) referral-reward))
    
    (ok referral-reward)
  )
)

;; Award Milestone Reward
(define-public (award-milestone
  (volunteer-id uint)
  (milestone-type (string-ascii 20))
  (reward-amount uint)
  (volunteer-address principal)
)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-none (map-get? milestone-rewards { volunteer-id: volunteer-id, milestone-type: milestone-type })) err-already-claimed)
    
    (map-set milestone-rewards
      { volunteer-id: volunteer-id, milestone-type: milestone-type }
      {
        reward-amount: reward-amount,
        achieved-at: stacks-block-height,
        claimed: false
      }
    )
    
    ;; Award tokens directly
    (try! (ft-mint? volunfi-token reward-amount volunteer-address))
    (set-balance volunteer-address (+ (get-balance volunteer-address) reward-amount))
    
    (ok reward-amount)
  )
)

;; Staking Functions

;; Stake Tokens
(define-public (stake-tokens (amount uint))
  (let
    (
      (staker tx-sender)
      (current-balance (get-balance staker))
      (current-stake (default-to
        { staked-amount: u0, staked-at: u0, reward-debt: u0, voting-power: u0 }
        (map-get? staking-positions { address: staker })
      ))
    )
    (asserts! (>= amount min-stake-amount) err-insufficient-stake)
    (asserts! (>= current-balance amount) err-insufficient-balance)
    
    ;; Update balances
    (set-balance staker (- current-balance amount))
    (var-set total-staked (+ (var-get total-staked) amount))
    
    ;; Update staking position
    (map-set staking-positions
      { address: staker }
      {
        staked-amount: (+ (get staked-amount current-stake) amount),
        staked-at: stacks-block-height,
        reward-debt: (get reward-debt current-stake),
        voting-power: (+ (get voting-power current-stake) amount)
      }
    )
    
    (ok amount)
  )
)

;; Unstake Tokens
(define-public (unstake-tokens (amount uint))
  (let
    (
      (staker tx-sender)
      (current-stake (map-get? staking-positions { address: staker }))
    )
    (match current-stake
      stake-data
      (if (>= (get staked-amount stake-data) amount)
        (begin
          ;; Update balances
          (set-balance staker (+ (get-balance staker) amount))
          (var-set total-staked (- (var-get total-staked) amount))
          
          ;; Update staking position
          (map-set staking-positions
            { address: staker }
            (merge stake-data {
              staked-amount: (- (get staked-amount stake-data) amount),
              voting-power: (- (get voting-power stake-data) amount)
            })
          )
          
          (ok amount)
        )
        err-insufficient-stake
      )
      err-not-found
    )
  )
)

;; Read-Only Functions

;; Get Volunteer Rewards Info
(define-read-only (get-volunteer-rewards (volunteer-id uint))
  (map-get? volunteer-rewards { volunteer-id: volunteer-id })
)

;; Get Reward Claim Info
(define-read-only (get-reward-claim (volunteer-id uint) (activity-id uint))
  (map-get? reward-claims { volunteer-id: volunteer-id, activity-id: activity-id })
)

;; Get Staking Position
(define-read-only (get-staking-position (address principal))
  (map-get? staking-positions { address: address })
)

;; Get Milestone Reward
(define-read-only (get-milestone-reward (volunteer-id uint) (milestone-type (string-ascii 20)))
  (map-get? milestone-rewards { volunteer-id: volunteer-id, milestone-type: milestone-type })
)

;; Get Rewards Pool
(define-read-only (get-rewards-pool)
  (var-get rewards-pool)
)

;; Get Total Staked
(define-read-only (get-total-staked)
  (var-get total-staked)
)

;; Calculate Estimated Reward
(define-read-only (calculate-estimated-reward (hours uint) (impact-level uint) (consistency-streak uint))
  (let
    (
      (base-reward (calculate-impact-reward hours impact-level))
      (bonus (calculate-consistency-bonus consistency-streak))
    )
    (+ base-reward bonus)
  )
)

