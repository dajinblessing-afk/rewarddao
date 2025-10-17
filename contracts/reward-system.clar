;; RewardDAO - Reward System Smart Contract
;; This contract manages TEACH token distribution, teacher nominations, and reward processing

;; Constants
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-NOMINATION-NOT-FOUND (err u201))
(define-constant ERR-NOMINATION-ALREADY-EXISTS (err u202))
(define-constant ERR-TEACHER-NOT-FOUND (err u203))
(define-constant ERR-INVALID-AMOUNT (err u204))
(define-constant ERR-INSUFFICIENT-BALANCE (err u205))
(define-constant ERR-NOMINATION-EXPIRED (err u206))
(define-constant ERR-NOMINATION-NOT-ACTIVE (err u207))
(define-constant ERR-ALREADY-VOTED (err u208))
(define-constant ERR-INVALID-CATEGORY (err u209))
(define-constant ERR-NOMINATION-NOT-APPROVED (err u210))
(define-constant ERR-VOTING-PERIOD-ENDED (err u211))
(define-constant ERR-MINIMUM-VOTES-NOT-REACHED (err u212))
(define-constant ERR-REWARD-ALREADY-DISTRIBUTED (err u213))

;; Contract admin
(define-data-var contract-admin principal tx-sender)

;; Counters
(define-data-var nomination-counter uint u0)
(define-data-var reward-counter uint u0)

;; TEACH Token Configuration
(define-data-var token-name (string-ascii 32) "Teacher Reward Token")
(define-data-var token-symbol (string-ascii 10) "TEACH")
(define-data-var token-decimals uint u6)
(define-data-var total-token-supply uint u0)
(define-data-var max-token-supply uint u100000000) ;; 100 million tokens max

;; Voting Configuration
(define-data-var voting-period uint u144) ;; ~24 hours in blocks
(define-data-var minimum-votes uint u3) ;; Minimum votes required
(define-data-var approval-threshold uint u60) ;; 60% approval needed

;; Reward Categories and Amounts
(define-map reward-categories
  { category: (string-ascii 50) }
  {
    token-amount: uint,
    description: (string-ascii 200),
    is-active: bool
  }
)

;; Teacher Nominations
(define-map nominations
  { nomination-id: uint }
  {
    teacher-id: uint,
    nominator: principal,
    category: (string-ascii 50),
    description: (string-ascii 500),
    evidence-hash: (string-ascii 64),
    nomination-date: uint,
    voting-end-date: uint,
    votes-for: uint,
    votes-against: uint,
    total-voters: uint,
    status: (string-ascii 20),
    reward-amount: uint,
    is-approved: bool,
    approval-date: (optional uint),
    reward-distributed: bool
  }
)

;; Voting Records
(define-map nomination-votes
  { nomination-id: uint, voter: principal }
  {
    vote: bool,
    vote-weight: uint,
    vote-date: uint
  }
)

;; TEACH Token Balances
(define-map teach-token-balances
  { holder: principal }
  { balance: uint }
)

;; Teacher Reward History
(define-map teacher-rewards
  { teacher-id: uint, reward-index: uint }
  {
    nomination-id: uint,
    reward-amount: uint,
    reward-date: uint,
    category: (string-ascii 50)
  }
)

;; Teacher Reward Counters
(define-map teacher-reward-counters
  { teacher-id: uint }
  { total-rewards: uint }
)

;; Nomination Categories
(define-map nomination-categories
  { nominator: principal, category: (string-ascii 50) }
  { nomination-count: uint, last-nomination: uint }
)

;; Admin Functions

;; Set new contract admin
(define-public (set-admin (new-admin principal))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR-NOT-AUTHORIZED)
    (var-set contract-admin new-admin)
    (ok true)
  )
)

;; Initialize reward categories
(define-public (initialize-reward-categories)
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR-NOT-AUTHORIZED)
    
    ;; Initialize standard reward categories
    (map-set reward-categories
      { category: "teaching-excellence" }
      { token-amount: u1000000000, description: "Outstanding teaching performance and student outcomes", is-active: true }
    )
    
    (map-set reward-categories
      { category: "student-impact" }
      { token-amount: u750000000, description: "Significant positive impact on student development", is-active: true }
    )
    
    (map-set reward-categories
      { category: "innovation-education" }
      { token-amount: u500000000, description: "Creative and innovative teaching methodologies", is-active: true }
    )
    
    (map-set reward-categories
      { category: "mentorship" }
      { token-amount: u300000000, description: "Excellence in mentoring fellow teachers", is-active: true }
    )
    
    (map-set reward-categories
      { category: "community-service" }
      { token-amount: u250000000, description: "Outstanding community service and outreach", is-active: true }
    )
    
    (ok true)
  )
)

;; Update reward category
(define-public (update-reward-category 
  (category (string-ascii 50))
  (token-amount uint)
  (description (string-ascii 200))
  (is-active bool)
)
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR-NOT-AUTHORIZED)
    (map-set reward-categories
      { category: category }
      {
        token-amount: token-amount,
        description: description,
        is-active: is-active
      }
    )
    (ok true)
  )
)

;; Update voting parameters
(define-public (update-voting-parameters 
  (new-voting-period uint)
  (new-minimum-votes uint)
  (new-approval-threshold uint)
)
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) ERR-NOT-AUTHORIZED)
    (asserts! (<= new-approval-threshold u100) ERR-INVALID-AMOUNT)
    (asserts! (> new-minimum-votes u0) ERR-INVALID-AMOUNT)
    
    (var-set voting-period new-voting-period)
    (var-set minimum-votes new-minimum-votes)
    (var-set approval-threshold new-approval-threshold)
    (ok true)
  )
)

;; Nomination Functions

;; Submit teacher nomination
(define-public (nominate-teacher
  (teacher-id uint)
  (category (string-ascii 50))
  (description (string-ascii 500))
  (evidence-hash (string-ascii 64))
)
  (let (
    (new-nomination-id (+ (var-get nomination-counter) u1))
    (category-info (unwrap! (map-get? reward-categories { category: category }) ERR-INVALID-CATEGORY))
    (voting-end (+ stacks-block-height (var-get voting-period)))
  )
    (begin
      ;; Validate category is active
      (asserts! (get is-active category-info) ERR-INVALID-CATEGORY)
      
      ;; Update counter
      (var-set nomination-counter new-nomination-id)
      
      ;; Create nomination
      (map-set nominations
        { nomination-id: new-nomination-id }
        {
          teacher-id: teacher-id,
          nominator: tx-sender,
          category: category,
          description: description,
          evidence-hash: evidence-hash,
          nomination-date: stacks-block-height,
          voting-end-date: voting-end,
          votes-for: u0,
          votes-against: u0,
          total-voters: u0,
          status: "pending",
          reward-amount: (get token-amount category-info),
          is-approved: false,
          approval-date: none,
          reward-distributed: false
        }
      )
      
      ;; Update nominator category statistics
      (let (
        (current-stats (default-to { nomination-count: u0, last-nomination: u0 } 
                                   (map-get? nomination-categories { nominator: tx-sender, category: category })))
      )
        (map-set nomination-categories
          { nominator: tx-sender, category: category }
          {
            nomination-count: (+ (get nomination-count current-stats) u1),
            last-nomination: stacks-block-height
          }
        )
      )
      
      (ok new-nomination-id)
    )
  )
)

;; Vote on nomination
(define-public (vote-on-nomination (nomination-id uint) (vote bool))
  (let (
    (nomination-info (unwrap! (map-get? nominations { nomination-id: nomination-id }) ERR-NOMINATION-NOT-FOUND))
    (vote-weight u1) ;; Simple 1 vote per person for now
  )
    (begin
      ;; Validate voting period
      (asserts! (<= stacks-block-height (get voting-end-date nomination-info)) ERR-VOTING-PERIOD-ENDED)
      (asserts! (is-eq (get status nomination-info) "pending") ERR-NOMINATION-NOT-ACTIVE)
      
      ;; Check if already voted
      (asserts! (is-none (map-get? nomination-votes { nomination-id: nomination-id, voter: tx-sender })) ERR-ALREADY-VOTED)
      
      ;; Record vote
      (map-set nomination-votes
        { nomination-id: nomination-id, voter: tx-sender }
        {
          vote: vote,
          vote-weight: vote-weight,
          vote-date: stacks-block-height
        }
      )
      
      ;; Update nomination vote counts
      (map-set nominations
        { nomination-id: nomination-id }
        (merge nomination-info {
          votes-for: (if vote (+ (get votes-for nomination-info) vote-weight) (get votes-for nomination-info)),
          votes-against: (if vote (get votes-against nomination-info) (+ (get votes-against nomination-info) vote-weight)),
          total-voters: (+ (get total-voters nomination-info) u1)
        })
      )
      
      (ok true)
    )
  )
)

;; Process nomination (check if approved after voting period)
(define-public (process-nomination (nomination-id uint))
  (let (
    (nomination-info (unwrap! (map-get? nominations { nomination-id: nomination-id }) ERR-NOMINATION-NOT-FOUND))
    (total-votes (+ (get votes-for nomination-info) (get votes-against nomination-info)))
    (approval-rate (if (> total-votes u0) (/ (* (get votes-for nomination-info) u100) total-votes) u0))
  )
    (begin
      ;; Check if voting period has ended
      (asserts! (> stacks-block-height (get voting-end-date nomination-info)) ERR-VOTING-PERIOD-ENDED)
      (asserts! (is-eq (get status nomination-info) "pending") ERR-NOMINATION-NOT-ACTIVE)
      
      ;; Check if minimum votes reached
      (asserts! (>= total-votes (var-get minimum-votes)) ERR-MINIMUM-VOTES-NOT-REACHED)
      
      ;; Determine if approved
      (let (
        (is-approved (>= approval-rate (var-get approval-threshold)))
        (new-status (if is-approved "approved" "rejected"))
      )
        ;; Update nomination status
        (map-set nominations
          { nomination-id: nomination-id }
          (merge nomination-info {
            is-approved: is-approved,
            status: new-status,
            approval-date: (some stacks-block-height)
          })
        )
        
        ;; If approved, distribute rewards
        (if is-approved
          (begin
            (try! (distribute-reward nomination-id))
            (ok true)
          )
          (ok false)
        )
      )
    )
  )
)

;; Distribute reward tokens
(define-private (distribute-reward (nomination-id uint))
  (let (
    (nomination-info (unwrap! (map-get? nominations { nomination-id: nomination-id }) ERR-NOMINATION-NOT-FOUND))
    (reward-amount (get reward-amount nomination-info))
    (teacher-id (get teacher-id nomination-info))
  )
    (begin
      (asserts! (get is-approved nomination-info) ERR-NOMINATION-NOT-APPROVED)
      (asserts! (not (get reward-distributed nomination-info)) ERR-REWARD-ALREADY-DISTRIBUTED)
      
      ;; Note: In practice, we would need teacher's principal address from teacher-registry
      ;; For this standalone version, we'll record the reward and update nomination
      
      ;; Update total token supply
      (var-set total-token-supply (+ (var-get total-token-supply) reward-amount))
      
      ;; Record teacher reward
      (let (
        (reward-count (default-to u0 (get total-rewards (map-get? teacher-reward-counters { teacher-id: teacher-id }))))
        (new-reward-id (+ (var-get reward-counter) u1))
      )
        ;; Update reward counter
        (var-set reward-counter new-reward-id)
        
        ;; Record reward in teacher history
        (map-set teacher-rewards
          { teacher-id: teacher-id, reward-index: reward-count }
          {
            nomination-id: nomination-id,
            reward-amount: reward-amount,
            reward-date: stacks-block-height,
            category: (get category nomination-info)
          }
        )
        
        ;; Update teacher reward counter
        (map-set teacher-reward-counters
          { teacher-id: teacher-id }
          { total-rewards: (+ reward-count u1) }
        )
        
        ;; Mark reward as distributed
        (map-set nominations
          { nomination-id: nomination-id }
          (merge nomination-info { reward-distributed: true })
        )
        
        (ok true)
      )
    )
  )
)

;; TEACH Token Functions

;; Mint tokens directly to address (admin only)
(define-public (mint-tokens (recipient principal) (amount uint))
  (let (
    (current-balance (default-to u0 (get balance (map-get? teach-token-balances { holder: recipient }))))
    (new-supply (+ (var-get total-token-supply) amount))
  )
    (begin
      (asserts! (is-eq tx-sender (var-get contract-admin)) ERR-NOT-AUTHORIZED)
      (asserts! (<= new-supply (var-get max-token-supply)) ERR-INVALID-AMOUNT)
      
      ;; Update recipient balance
      (map-set teach-token-balances
        { holder: recipient }
        { balance: (+ current-balance amount) }
      )
      
      ;; Update total supply
      (var-set total-token-supply new-supply)
      
      (ok amount)
    )
  )
)

;; Transfer TEACH tokens
(define-public (transfer-tokens (recipient principal) (amount uint))
  (let (
    (sender-balance (default-to u0 (get balance (map-get? teach-token-balances { holder: tx-sender }))))
    (recipient-balance (default-to u0 (get balance (map-get? teach-token-balances { holder: recipient }))))
  )
    (begin
      (asserts! (>= sender-balance amount) ERR-INSUFFICIENT-BALANCE)
      (asserts! (> amount u0) ERR-INVALID-AMOUNT)
      
      ;; Update sender balance
      (map-set teach-token-balances
        { holder: tx-sender }
        { balance: (- sender-balance amount) }
      )
      
      ;; Update recipient balance
      (map-set teach-token-balances
        { holder: recipient }
        { balance: (+ recipient-balance amount) }
      )
      
      (ok amount)
    )
  )
)

;; Read-only Functions

;; Get nomination information
(define-read-only (get-nomination-info (nomination-id uint))
  (map-get? nominations { nomination-id: nomination-id })
)

;; Get vote information
(define-read-only (get-vote-info (nomination-id uint) (voter principal))
  (map-get? nomination-votes { nomination-id: nomination-id, voter: voter })
)

;; Get teacher TEACH token balance
(define-read-only (get-teacher-tokens (holder principal))
  (default-to u0 (get balance (map-get? teach-token-balances { holder: holder })))
)

;; Get teacher reward history
(define-read-only (get-teacher-reward (teacher-id uint) (reward-index uint))
  (map-get? teacher-rewards { teacher-id: teacher-id, reward-index: reward-index })
)

;; Get teacher total rewards count
(define-read-only (get-teacher-reward-count (teacher-id uint))
  (default-to u0 (get total-rewards (map-get? teacher-reward-counters { teacher-id: teacher-id })))
)

;; Get reward category information
(define-read-only (get-reward-category (category (string-ascii 50)))
  (map-get? reward-categories { category: category })
)

;; Get nomination statistics for nominator/category
(define-read-only (get-nomination-stats (nominator principal) (category (string-ascii 50)))
  (map-get? nomination-categories { nominator: nominator, category: category })
)

;; Calculate reward amount for category
(define-read-only (calculate-reward-amount (category (string-ascii 50)))
  (match (map-get? reward-categories { category: category })
    category-info (if (get is-active category-info) 
                     (ok (get token-amount category-info))
                     ERR-INVALID-CATEGORY)
    ERR-INVALID-CATEGORY
  )
)

;; Get token metadata
(define-read-only (get-token-name)
  (var-get token-name)
)

(define-read-only (get-token-symbol)
  (var-get token-symbol)
)

(define-read-only (get-token-decimals)
  (var-get token-decimals)
)

(define-read-only (get-total-token-supply)
  (var-get total-token-supply)
)

(define-read-only (get-max-token-supply)
  (var-get max-token-supply)
)

;; Get voting configuration
(define-read-only (get-voting-config)
  {
    voting-period: (var-get voting-period),
    minimum-votes: (var-get minimum-votes),
    approval-threshold: (var-get approval-threshold)
  }
)

;; Get contract statistics
(define-read-only (get-contract-stats)
  {
    total-nominations: (var-get nomination-counter),
    total-rewards-distributed: (var-get reward-counter),
    total-token-supply: (var-get total-token-supply),
    max-token-supply: (var-get max-token-supply)
  }
)

;; Get contract admin
(define-read-only (get-contract-admin)
  (var-get contract-admin)
)

;; title: reward-system
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

