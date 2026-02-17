;; title: RoadmapDAO
;; version: 1.0.0
;; summary: Product roadmap governance with stake-weighted voting and token-incentivized feature prioritization
;; description:
;;   RoadmapDAO enables community-driven product roadmap governance. Token holders stake
;;   RDAO governance tokens to gain voting power. Anyone can propose features, and
;;   stakeholders vote with their stake weight. Features are prioritized by weighted
;;   vote tallies. Proposers and active voters earn RDAO token rewards for participation.

;; ============================================================
;;  CONSTANTS
;; ============================================================

(define-constant CONTRACT-OWNER tx-sender)

;; Error codes
(define-constant ERR-NOT-AUTHORIZED          (err u100))
(define-constant ERR-ALREADY-INITIALIZED     (err u101))
(define-constant ERR-NOT-INITIALIZED         (err u102))
(define-constant ERR-INVALID-AMOUNT          (err u103))
(define-constant ERR-INSUFFICIENT-STAKE      (err u104))
(define-constant ERR-PROPOSAL-NOT-FOUND      (err u105))
(define-constant ERR-PROPOSAL-CLOSED         (err u106))
(define-constant ERR-PROPOSAL-ACTIVE         (err u107))
(define-constant ERR-ALREADY-VOTED           (err u108))
(define-constant ERR-NO-STAKE               (err u109))
(define-constant ERR-TRANSFER-FAILED         (err u110))
(define-constant ERR-REWARD-ALREADY-CLAIMED  (err u111))
(define-constant ERR-VOTING-PERIOD-NOT-ENDED (err u112))
(define-constant ERR-ZERO-SUPPLY             (err u113))
(define-constant ERR-INVALID-TITLE           (err u114))
(define-constant ERR-INVALID-DESCRIPTION     (err u115))
(define-constant ERR-INVALID-DURATION        (err u116))

;; Governance parameters
(define-constant MIN-STAKE-TO-PROPOSE        u100)    ;; minimum tokens staked to submit a proposal
(define-constant MIN-VOTING-PERIOD-BLOCKS    u144)    ;; ~1 day at 10-min blocks
(define-constant MAX-VOTING-PERIOD-BLOCKS    u4320)   ;; ~30 days
(define-constant PROPOSAL-REWARD             u50)     ;; RDAO rewarded to proposer on close
(define-constant VOTER-REWARD-PER-VOTE       u10)     ;; RDAO rewarded per vote cast
(define-constant PRECISION                   u1000000) ;; 6 decimal precision for weights

;; ============================================================
;;  FUNGIBLE TOKEN  -  RDAO governance token
;; ============================================================

(define-fungible-token rdao-token)

;; ============================================================
;;  DATA VARS
;; ============================================================

(define-data-var contract-initialized bool false)
(define-data-var total-staked         uint u0)
(define-data-var proposal-count       uint u0)
(define-data-var treasury-balance     uint u0)  ;; RDAO held for rewards

;; ============================================================
;;  DATA MAPS
;; ============================================================

;; Staking ledger
(define-map stakes
  { staker: principal }
  { amount: uint, staked-at-block: uint }
)

;; Feature proposals
(define-map proposals
  { id: uint }
  {
    proposer:     principal,
    title:        (string-ascii 80),
    description:  (string-utf8 500),
    created-at:   uint,          ;; block height
    end-block:    uint,          ;; voting closes at this block
    yes-weight:   uint,          ;; sum of stake-weights for YES
    no-weight:    uint,          ;; sum of stake-weights for NO
    total-voters: uint,
    status:       (string-ascii 10), ;; "active" | "passed" | "rejected"
    reward-pool:  uint           ;; RDAO set aside for voter rewards
  }
)

;; Vote records - prevents double-voting
(define-map votes
  { proposal-id: uint, voter: principal }
  { support: bool, weight: uint, rewarded: bool }
)

;; Per-principal reward ledger
(define-map unclaimed-rewards
  { recipient: principal }
  { amount: uint }
)

;; ============================================================
;;  PRIVATE HELPERS
;; ============================================================

(define-private (is-contract-owner)
  (is-eq tx-sender CONTRACT-OWNER)
)

(define-private (get-stake (who principal))
  (default-to u0
    (get amount (map-get? stakes { staker: who }))
  )
)

;; Compute stake weight as a fraction of total staked (scaled by PRECISION)
(define-private (compute-weight (stake-amount uint))
  (let ((total (var-get total-staked)))
    (if (is-eq total u0)
      u0
      (/ (* stake-amount PRECISION) total)
    )
  )
)

(define-private (accumulate-reward (recipient principal) (amount uint))
  (let ((current (default-to u0
                    (get amount (map-get? unclaimed-rewards { recipient: recipient })))))
    (map-set unclaimed-rewards
      { recipient: recipient }
      { amount: (+ current amount) }
    )
  )
)

;; ============================================================
;;  INITIALIZATION
;; ============================================================

;; Initialize contract and mint initial token supply to owner
(define-public (initialize (initial-supply uint))
  (begin
    (asserts! (is-contract-owner)          ERR-NOT-AUTHORIZED)
    (asserts! (not (var-get contract-initialized)) ERR-ALREADY-INITIALIZED)
    (asserts! (> initial-supply u0)        ERR-INVALID-AMOUNT)

    (try! (ft-mint? rdao-token initial-supply tx-sender))

    ;; Fund treasury with 10% of supply for rewards
    (let ((treasury-seed (/ initial-supply u10)))
      (try! (ft-transfer? rdao-token treasury-seed tx-sender (as-contract tx-sender)))
      (var-set treasury-balance treasury-seed)
    )

    (var-set contract-initialized true)
    (ok true)
  )
)

;; ============================================================
;;  STAKING
;; ============================================================

;; Stake RDAO tokens to gain voting power
(define-public (stake (amount uint))
  (begin
    (asserts! (var-get contract-initialized) ERR-NOT-INITIALIZED)
    (asserts! (> amount u0)                  ERR-INVALID-AMOUNT)

    (try! (ft-transfer? rdao-token amount tx-sender (as-contract tx-sender)))

    (let ((existing (get-stake tx-sender)))
      (map-set stakes
        { staker: tx-sender }
        { amount: (+ existing amount), staked-at-block: stacks-block-height }
      )
      (var-set total-staked (+ (var-get total-staked) amount))
    )
    (ok true)
  )
)

;; Unstake RDAO tokens (removes voting power)
(define-public (unstake (amount uint))
  (begin
    (asserts! (var-get contract-initialized) ERR-NOT-INITIALIZED)
    (asserts! (> amount u0)                  ERR-INVALID-AMOUNT)

    (let ((current (get-stake tx-sender)))
      (asserts! (>= current amount) ERR-INSUFFICIENT-STAKE)

      (try! (as-contract
        (ft-transfer? rdao-token amount tx-sender (unwrap-panic (get staker (some { staker: tx-sender }))))
      ))

      (let ((new-amount (- current amount)))
        (if (is-eq new-amount u0)
          (map-delete stakes { staker: tx-sender })
          (map-set stakes
            { staker: tx-sender }
            { amount: new-amount, staked-at-block: stacks-block-height }
          )
        )
        (var-set total-staked (- (var-get total-staked) amount))
      )
    )
    (ok true)
  )
)

;; ============================================================
;;  PROPOSALS
;; ============================================================

;; Submit a new feature proposal
(define-public (submit-proposal
    (title       (string-ascii 80))
    (description (string-utf8 500))
    (duration    uint)              ;; voting period in blocks
  )
  (begin
    (asserts! (var-get contract-initialized)       ERR-NOT-INITIALIZED)
    (asserts! (>= (get-stake tx-sender) MIN-STAKE-TO-PROPOSE) ERR-NO-STAKE)
    (asserts! (> (len title) u0)                   ERR-INVALID-TITLE)
    (asserts! (> (len description) u0)             ERR-INVALID-DESCRIPTION)
    (asserts! (and (>= duration MIN-VOTING-PERIOD-BLOCKS)
                   (<= duration MAX-VOTING-PERIOD-BLOCKS))
              ERR-INVALID-DURATION)

    (let (
      (id         (+ (var-get proposal-count) u1))
      (end-block  (+ stacks-block-height duration))
      ;; Set aside PROPOSAL-REWARD from treasury for voter rewards
      (pool       (if (>= (var-get treasury-balance) PROPOSAL-REWARD)
                    PROPOSAL-REWARD
                    u0))
    )
      (map-set proposals
        { id: id }
        {
          proposer:     tx-sender,
          title:        title,
          description:  description,
          created-at:   stacks-block-height,
          end-block:    end-block,
          yes-weight:   u0,
          no-weight:    u0,
          total-voters: u0,
          status:       "active",
          reward-pool:  pool
        }
      )
      (var-set proposal-count id)

      ;; Deduct from treasury
      (if (> pool u0)
        (var-set treasury-balance (- (var-get treasury-balance) pool))
        true
      )
      (ok id)
    )
  )
)

;; ============================================================
;;  VOTING
;; ============================================================

;; Cast a vote on an active proposal
(define-public (vote (proposal-id uint) (support bool))
  (begin
    (asserts! (var-get contract-initialized) ERR-NOT-INITIALIZED)

    (let (
      (stake-amount (get-stake tx-sender))
      (proposal     (unwrap! (map-get? proposals { id: proposal-id }) ERR-PROPOSAL-NOT-FOUND))
    )
      (asserts! (> stake-amount u0)                          ERR-NO-STAKE)
      (asserts! (is-eq (get status proposal) "active")       ERR-PROPOSAL-CLOSED)
      (asserts! (<= stacks-block-height (get end-block proposal))   ERR-PROPOSAL-CLOSED)
      (asserts! (is-none (map-get? votes { proposal-id: proposal-id, voter: tx-sender }))
                ERR-ALREADY-VOTED)

      (let ((weight (compute-weight stake-amount)))
        ;; Record vote
        (map-set votes
          { proposal-id: proposal-id, voter: tx-sender }
          { support: support, weight: weight, rewarded: false }
        )

        ;; Update proposal tallies
        (map-set proposals
          { id: proposal-id }
          (merge proposal {
            yes-weight:   (if support
                            (+ (get yes-weight proposal) weight)
                            (get yes-weight proposal)),
            no-weight:    (if support
                            (get no-weight proposal)
                            (+ (get no-weight proposal) weight)),
            total-voters: (+ (get total-voters proposal) u1)
          })
        )
      )
      (ok true)
    )
  )
)

;; ============================================================
;;  CLOSE PROPOSAL & DISTRIBUTE REWARDS
;; ============================================================

;; Finalize a proposal after its voting period has ended
(define-public (close-proposal (proposal-id uint))
  (begin
    (asserts! (var-get contract-initialized) ERR-NOT-INITIALIZED)

    (let ((proposal (unwrap! (map-get? proposals { id: proposal-id }) ERR-PROPOSAL-NOT-FOUND)))
      (asserts! (is-eq (get status proposal) "active")  ERR-PROPOSAL-CLOSED)
      (asserts! (> stacks-block-height (get end-block proposal)) ERR-VOTING-PERIOD-NOT-ENDED)

      (let ((outcome (if (> (get yes-weight proposal) (get no-weight proposal))
                       "passed"
                       "rejected")))
        ;; Update status
        (map-set proposals
          { id: proposal-id }
          (merge proposal { status: outcome })
        )

        ;; Reward proposer from treasury if proposal passed
        (if (and (is-eq outcome "passed")
                 (>= (var-get treasury-balance) PROPOSAL-REWARD))
          (begin
            (accumulate-reward (get proposer proposal) PROPOSAL-REWARD)
            (var-set treasury-balance (- (var-get treasury-balance) PROPOSAL-REWARD))
          )
          true
        )

        (ok outcome)
      )
    )
  )
)

;; Claim voter reward for a specific finalized proposal
(define-public (claim-voter-reward (proposal-id uint))
  (begin
    (asserts! (var-get contract-initialized) ERR-NOT-INITIALIZED)

    (let (
      (proposal  (unwrap! (map-get? proposals { id: proposal-id }) ERR-PROPOSAL-NOT-FOUND))
      (vote-info (unwrap! (map-get? votes { proposal-id: proposal-id, voter: tx-sender }) ERR-PROPOSAL-NOT-FOUND))
    )
      (asserts! (not (is-eq (get status proposal) "active")) ERR-PROPOSAL-ACTIVE)
      (asserts! (not (get rewarded vote-info))               ERR-REWARD-ALREADY-CLAIMED)

      ;; Mark vote as rewarded
      (map-set votes
        { proposal-id: proposal-id, voter: tx-sender }
        (merge vote-info { rewarded: true })
      )

      ;; Credit voter reward if pool allows
      (let ((pool (get reward-pool proposal)))
        (if (>= pool VOTER-REWARD-PER-VOTE)
          (begin
            (accumulate-reward tx-sender VOTER-REWARD-PER-VOTE)
            ;; Reduce remaining pool in proposal (informational)
            (map-set proposals
              { id: proposal-id }
              (merge proposal { reward-pool: (- pool VOTER-REWARD-PER-VOTE) })
            )
          )
          true
        )
      )
      (ok true)
    )
  )
)

;; Withdraw all accumulated rewards to caller's wallet
(define-public (withdraw-rewards)
  (begin
    (asserts! (var-get contract-initialized) ERR-NOT-INITIALIZED)

    (let ((reward-entry (map-get? unclaimed-rewards { recipient: tx-sender })))
      (let ((amount (default-to u0 (get amount reward-entry))))
        (asserts! (> amount u0) ERR-INVALID-AMOUNT)

        ;; Clear balance first (checks-effects-interactions)
        (map-set unclaimed-rewards { recipient: tx-sender } { amount: u0 })

        (try! (as-contract
          (ft-transfer? rdao-token amount tx-sender tx-sender)
        ))
        (ok amount)
      )
    )
  )
)

;; ============================================================
;;  ADMIN
;; ============================================================

;; Fund the treasury with additional RDAO tokens
(define-public (fund-treasury (amount uint))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (asserts! (> amount u0)       ERR-INVALID-AMOUNT)

    (try! (ft-transfer? rdao-token amount tx-sender (as-contract tx-sender)))
    (var-set treasury-balance (+ (var-get treasury-balance) amount))
    (ok true)
  )
)

;; ============================================================
;;  READ-ONLY FUNCTIONS
;; ============================================================

(define-read-only (get-proposal (id uint))
  (map-get? proposals { id: id })
)

(define-read-only (get-vote (proposal-id uint) (voter principal))
  (map-get? votes { proposal-id: proposal-id, voter: voter })
)

(define-read-only (get-stake-info (who principal))
  (map-get? stakes { staker: who })
)

(define-read-only (get-voting-power (who principal))
  (compute-weight (get-stake who))
)

(define-read-only (get-unclaimed-rewards (who principal))
  (default-to u0
    (get amount (map-get? unclaimed-rewards { recipient: who }))
  )
)

(define-read-only (get-total-staked)
  (var-get total-staked)
)

(define-read-only (get-proposal-count)
  (var-get proposal-count)
)

(define-read-only (get-treasury-balance)
  (var-get treasury-balance)
)

(define-read-only (get-token-balance (who principal))
  (ft-get-balance rdao-token who)
)

(define-read-only (get-total-token-supply)
  (ft-get-supply rdao-token)
)

;; Returns a snapshot of the top-level DAO state
(define-read-only (get-dao-info)
  {
    initialized:    (var-get contract-initialized),
    total-staked:   (var-get total-staked),
    proposal-count: (var-get proposal-count),
    treasury:       (var-get treasury-balance),
    token-supply:   (ft-get-supply rdao-token)
  }
)
