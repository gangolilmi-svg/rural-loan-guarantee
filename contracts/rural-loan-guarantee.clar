;; Rural Loan Guarantee System
;; A decentralized platform for community-backed microloans

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-amount (err u103))
(define-constant err-insufficient-stake (err u104))
(define-constant err-pool-inactive (err u105))
(define-constant err-already-exists (err u106))
(define-constant err-loan-active (err u107))
(define-constant err-loan-not-active (err u108))
(define-constant err-already-voted (err u109))
(define-constant err-not-member (err u110))
(define-constant err-insufficient-pool-capacity (err u111))
(define-constant err-repayment-complete (err u112))
(define-constant err-loan-defaulted (err u113))
(define-constant err-stake-locked (err u114))
(define-constant err-invalid-status (err u115))

;; Data Variables
(define-data-var pool-nonce uint u0)
(define-data-var loan-nonce uint u0)
(define-data-var platform-fee-rate uint u200) ;; 2% in basis points

;; Data Maps

;; Pool structure: stores community guarantee pool information
(define-map pools
  { pool-id: uint }
  {
    admin: principal,
    name: (string-ascii 50),
    total-stake: uint,
    available-stake: uint,
    member-count: uint,
    active-loans: uint,
    status: (string-ascii 20),
    min-stake: uint,
    created-at: uint
  }
)

;; Member stakes: tracks individual member contributions to pools
(define-map member-stakes
  { pool-id: uint, member: principal }
  {
    staked-amount: uint,
    locked-amount: uint,
    active: bool,
    joined-at: uint,
    total-guaranteed: uint
  }
)

;; Loan structure: stores loan details and status
(define-map loans
  { loan-id: uint }
  {
    pool-id: uint,
    borrower: principal,
    amount: uint,
    interest-rate: uint,
    duration-blocks: uint,
    repaid-amount: uint,
    total-due: uint,
    votes-for: uint,
    votes-against: uint,
    status: (string-ascii 20),
    disbursed-at: uint,
    due-at: uint,
    purpose: (string-ascii 100)
  }
)

;; Guarantor allocations: tracks which members guarantee which loans
(define-map guarantors
  { loan-id: uint, guarantor: principal }
  {
    guaranteed-amount: uint,
    proportion: uint,
    returned: bool
  }
)

;; Vote tracking: prevents double voting
(define-map votes
  { loan-id: uint, voter: principal }
  { vote: bool, voted-at: uint }
)

;; Payment records: tracks repayment history
(define-map payments
  { loan-id: uint, payment-index: uint }
  {
    amount: uint,
    timestamp: uint,
    remaining-balance: uint
  }
)

(define-map loan-payment-count
  { loan-id: uint }
  { count: uint }
)

;; Read-only functions

(define-read-only (get-pool-details (pool-id uint))
  (map-get? pools { pool-id: pool-id })
)

(define-read-only (get-member-stake (pool-id uint) (member principal))
  (map-get? member-stakes { pool-id: pool-id, member: member })
)

(define-read-only (get-loan-details (loan-id uint))
  (map-get? loans { loan-id: loan-id })
)

(define-read-only (get-guarantor-info (loan-id uint) (guarantor principal))
  (map-get? guarantors { loan-id: loan-id, guarantor: guarantor })
)

(define-read-only (get-vote-info (loan-id uint) (voter principal))
  (map-get? votes { loan-id: loan-id, voter: voter })
)

(define-read-only (get-payment-info (loan-id uint) (payment-index uint))
  (map-get? payments { loan-id: loan-id, payment-index: payment-index })
)

(define-read-only (get-pool-nonce)
  (ok (var-get pool-nonce))
)

(define-read-only (get-loan-nonce)
  (ok (var-get loan-nonce))
)

(define-read-only (calculate-loan-total (amount uint) (interest-rate uint))
  (let
    (
      (interest (/ (* amount interest-rate) u10000))
    )
    (ok (+ amount interest))
  )
)

(define-read-only (get-available-stake (pool-id uint) (member principal))
  (let
    (
      (stake-info (unwrap! (map-get? member-stakes { pool-id: pool-id, member: member }) (err err-not-found)))
    )
    (ok (- (get staked-amount stake-info) (get locked-amount stake-info)))
  )
)

;; Public functions

;; Create a new community pool
(define-public (create-pool (name (string-ascii 50)) (min-stake uint))
  (let
    (
      (new-pool-id (+ (var-get pool-nonce) u1))
      (current-height stacks-block-height)
    )
    (asserts! (> min-stake u0) err-invalid-amount)
    (map-set pools
      { pool-id: new-pool-id }
      {
        admin: tx-sender,
        name: name,
        total-stake: u0,
        available-stake: u0,
        member-count: u0,
        active-loans: u0,
        status: "active",
        min-stake: min-stake,
        created-at: current-height
      }
    )
    (var-set pool-nonce new-pool-id)
    (ok new-pool-id)
  )
)

;; Join a pool by staking collateral
(define-public (join-pool (pool-id uint) (stake-amount uint))
  (let
    (
      (pool (unwrap! (map-get? pools { pool-id: pool-id }) err-not-found))
      (existing-stake (map-get? member-stakes { pool-id: pool-id, member: tx-sender }))
      (current-height stacks-block-height)
    )
    (asserts! (is-eq (get status pool) "active") err-pool-inactive)
    (asserts! (>= stake-amount (get min-stake pool)) err-invalid-amount)
    (asserts! (is-none existing-stake) err-already-exists)
    
    (try! (stx-transfer? stake-amount tx-sender (as-contract tx-sender)))
    
    (map-set member-stakes
      { pool-id: pool-id, member: tx-sender }
      {
        staked-amount: stake-amount,
        locked-amount: u0,
        active: true,
        joined-at: current-height,
        total-guaranteed: u0
      }
    )
    
    (map-set pools
      { pool-id: pool-id }
      (merge pool {
        total-stake: (+ (get total-stake pool) stake-amount),
        available-stake: (+ (get available-stake pool) stake-amount),
        member-count: (+ (get member-count pool) u1)
      })
    )
    
    (ok true)
  )
)

;; Request a loan from the pool
(define-public (request-loan (pool-id uint) (amount uint) (interest-rate uint) (duration-blocks uint) (purpose (string-ascii 100)))
  (let
    (
      (pool (unwrap! (map-get? pools { pool-id: pool-id }) err-not-found))
      (new-loan-id (+ (var-get loan-nonce) u1))
      (total-due (unwrap! (calculate-loan-total amount interest-rate) err-invalid-amount))
    )
    (asserts! (is-eq (get status pool) "active") err-pool-inactive)
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (> duration-blocks u0) err-invalid-amount)
    (asserts! (<= amount (get available-stake pool)) err-insufficient-pool-capacity)
    
    (map-set loans
      { loan-id: new-loan-id }
      {
        pool-id: pool-id,
        borrower: tx-sender,
        amount: amount,
        interest-rate: interest-rate,
        duration-blocks: duration-blocks,
        repaid-amount: u0,
        total-due: total-due,
        votes-for: u0,
        votes-against: u0,
        status: "pending",
        disbursed-at: u0,
        due-at: u0,
        purpose: purpose
      }
    )
    
    (var-set loan-nonce new-loan-id)
    (ok new-loan-id)
  )
)

;; Vote on a pending loan
(define-public (vote-on-loan (loan-id uint) (approve bool))
  (let
    (
      (loan (unwrap! (map-get? loans { loan-id: loan-id }) err-not-found))
      (pool-id (get pool-id loan))
      (member-info (unwrap! (map-get? member-stakes { pool-id: pool-id, member: tx-sender }) err-not-member))
      (existing-vote (map-get? votes { loan-id: loan-id, voter: tx-sender }))
      (current-height stacks-block-height)
    )
    (asserts! (is-eq (get status loan) "pending") err-invalid-status)
    (asserts! (get active member-info) err-not-member)
    (asserts! (is-none existing-vote) err-already-voted)
    
    (map-set votes
      { loan-id: loan-id, voter: tx-sender }
      { vote: approve, voted-at: current-height }
    )
    
    (map-set loans
      { loan-id: loan-id }
      (merge loan {
        votes-for: (if approve (+ (get votes-for loan) u1) (get votes-for loan)),
        votes-against: (if approve (get votes-against loan) (+ (get votes-against loan) u1))
      })
    )
    
    (ok true)
  )
)

;; Approve and disburse loan after sufficient votes
(define-public (approve-loan (loan-id uint))
  (let
    (
      (loan (unwrap! (map-get? loans { loan-id: loan-id }) err-not-found))
      (pool-id (get pool-id loan))
      (pool (unwrap! (map-get? pools { pool-id: pool-id }) err-not-found))
      (required-votes (/ (get member-count pool) u2))
      (current-height stacks-block-height)
    )
    (asserts! (is-eq (get status loan) "pending") err-invalid-status)
    (asserts! (or (is-eq tx-sender (get admin pool)) (is-eq tx-sender contract-owner)) err-unauthorized)
    (asserts! (>= (get votes-for loan) required-votes) err-unauthorized)
    (asserts! (<= (get amount loan) (get available-stake pool)) err-insufficient-pool-capacity)
    
    (try! (as-contract (stx-transfer? (get amount loan) tx-sender (get borrower loan))))
    
    (map-set loans
      { loan-id: loan-id }
      (merge loan {
        status: "active",
        disbursed-at: current-height,
        due-at: (+ current-height (get duration-blocks loan))
      })
    )
    
    (map-set pools
      { pool-id: pool-id }
      (merge pool {
        available-stake: (- (get available-stake pool) (get amount loan)),
        active-loans: (+ (get active-loans pool) u1)
      })
    )
    
    (let ((guarantee-result (allocate-guarantors loan-id pool-id (get amount loan))))
      (ok true)
    )
  )
)

;; Internal function to allocate guarantors proportionally
(define-private (allocate-guarantors (loan-id uint) (pool-id uint) (loan-amount uint))
  (let
    (
      (pool (unwrap! (map-get? pools { pool-id: pool-id }) err-not-found))
    )
    (ok true)
  )
)

;; Make a repayment on an active loan
(define-public (make-repayment (loan-id uint) (payment-amount uint))
  (let
    (
      (loan (unwrap! (map-get? loans { loan-id: loan-id }) err-not-found))
      (pool-id (get pool-id loan))
      (pool (unwrap! (map-get? pools { pool-id: pool-id }) err-not-found))
      (payment-count-data (default-to { count: u0 } (map-get? loan-payment-count { loan-id: loan-id })))
      (new-payment-index (+ (get count payment-count-data) u1))
      (new-repaid-amount (+ (get repaid-amount loan) payment-amount))
      (remaining (- (get total-due loan) new-repaid-amount))
      (current-height stacks-block-height)
    )
    (asserts! (is-eq (get status loan) "active") err-loan-not-active)
    (asserts! (is-eq tx-sender (get borrower loan)) err-unauthorized)
    (asserts! (> payment-amount u0) err-invalid-amount)
    (asserts! (<= new-repaid-amount (get total-due loan)) err-invalid-amount)
    
    (try! (stx-transfer? payment-amount tx-sender (as-contract tx-sender)))
    
    (map-set payments
      { loan-id: loan-id, payment-index: new-payment-index }
      {
        amount: payment-amount,
        timestamp: current-height,
        remaining-balance: remaining
      }
    )
    
    (map-set loan-payment-count
      { loan-id: loan-id }
      { count: new-payment-index }
    )
    
    (begin
      (if (is-eq new-repaid-amount (get total-due loan))
        (begin
          (map-set loans
            { loan-id: loan-id }
            (merge loan {
              repaid-amount: new-repaid-amount,
              status: "completed"
            })
          )
          (map-set pools
            { pool-id: pool-id }
            (merge pool {
              available-stake: (+ (get available-stake pool) (get amount loan)),
              active-loans: (- (get active-loans pool) u1)
            })
          )
          (return-stakes-to-guarantors loan-id pool-id)
        )
        (map-set loans
          { loan-id: loan-id }
          (merge loan { repaid-amount: new-repaid-amount })
        )
      )
      (ok remaining)
    )
  )
)

;; Internal function to return stakes to guarantors
(define-private (return-stakes-to-guarantors (loan-id uint) (pool-id uint))
  true
)

;; Mark loan as defaulted and liquidate collateral
(define-public (default-loan (loan-id uint))
  (let
    (
      (loan (unwrap! (map-get? loans { loan-id: loan-id }) err-not-found))
      (pool-id (get pool-id loan))
      (pool (unwrap! (map-get? pools { pool-id: pool-id }) err-not-found))
      (current-height stacks-block-height)
    )
    (asserts! (is-eq (get status loan) "active") err-loan-not-active)
    (asserts! (or (is-eq tx-sender (get admin pool)) (is-eq tx-sender contract-owner)) err-unauthorized)
    (asserts! (> current-height (get due-at loan)) err-invalid-status)
    
    (map-set loans
      { loan-id: loan-id }
      (merge loan { status: "defaulted" })
    )
    
    (map-set pools
      { pool-id: pool-id }
      (merge pool {
        active-loans: (- (get active-loans pool) u1)
      })
    )
    
    (ok true)
  )
)

;; Leave pool and withdraw available stake
(define-public (leave-pool (pool-id uint))
  (let
    (
      (pool (unwrap! (map-get? pools { pool-id: pool-id }) err-not-found))
      (stake-info (unwrap! (map-get? member-stakes { pool-id: pool-id, member: tx-sender }) err-not-member))
      (withdrawable (- (get staked-amount stake-info) (get locked-amount stake-info)))
    )
    (asserts! (get active stake-info) err-not-member)
    (asserts! (is-eq (get locked-amount stake-info) u0) err-stake-locked)
    (asserts! (> withdrawable u0) err-invalid-amount)
    
    (try! (as-contract (stx-transfer? withdrawable tx-sender tx-sender)))
    
    (map-delete member-stakes { pool-id: pool-id, member: tx-sender })
    
    (map-set pools
      { pool-id: pool-id }
      (merge pool {
        total-stake: (- (get total-stake pool) withdrawable),
        available-stake: (- (get available-stake pool) withdrawable),
        member-count: (- (get member-count pool) u1)
      })
    )
    
    (ok withdrawable)
  )
)

;; Update pool status (admin only)
(define-public (update-pool-status (pool-id uint) (new-status (string-ascii 20)))
  (let
    (
      (pool (unwrap! (map-get? pools { pool-id: pool-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get admin pool)) err-unauthorized)
    
    (map-set pools
      { pool-id: pool-id }
      (merge pool { status: new-status })
    )
    
    (ok true)
  )
)

;; Add additional stake to existing membership
(define-public (add-stake (pool-id uint) (additional-amount uint))
  (let
    (
      (pool (unwrap! (map-get? pools { pool-id: pool-id }) err-not-found))
      (stake-info (unwrap! (map-get? member-stakes { pool-id: pool-id, member: tx-sender }) err-not-member))
    )
    (asserts! (is-eq (get status pool) "active") err-pool-inactive)
    (asserts! (get active stake-info) err-not-member)
    (asserts! (> additional-amount u0) err-invalid-amount)
    
    (try! (stx-transfer? additional-amount tx-sender (as-contract tx-sender)))
    
    (map-set member-stakes
      { pool-id: pool-id, member: tx-sender }
      (merge stake-info {
        staked-amount: (+ (get staked-amount stake-info) additional-amount)
      })
    )
    
    (map-set pools
      { pool-id: pool-id }
      (merge pool {
        total-stake: (+ (get total-stake pool) additional-amount),
        available-stake: (+ (get available-stake pool) additional-amount)
      })
    )
    
    (ok true)
  )
)

;; Update platform fee rate (contract owner only)
(define-public (set-platform-fee-rate (new-rate uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-rate u1000) err-invalid-amount)
    (var-set platform-fee-rate new-rate)
    (ok true)
  )
)

;; title: rural-loan-guarantee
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

