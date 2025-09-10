;; support-credits
;; Mental health support credits management contract

;; Constants for error codes
(define-constant err-owner-only (err u200))
(define-constant err-not-authorized (err u201))
(define-constant err-insufficient-balance (err u202))
(define-constant err-invalid-amount (err u203))
(define-constant err-same-sender-recipient (err u204))
(define-constant err-account-not-found (err u205))
(define-constant err-insufficient-allowance (err u206))
(define-constant err-account-frozen (err u207))
(define-constant err-transfer-limit-exceeded (err u208))
(define-constant err-minting-disabled (err u209))
(define-constant err-burning-disabled (err u210))

;; Contract owner and administrators
(define-data-var contract-owner principal tx-sender)
(define-data-var minting-enabled bool true)
(define-data-var burning-enabled bool true)
(define-data-var max-supply uint u1000000000) ;; 1 billion credits max
(define-data-var transfer-fee uint u0) ;; Fee per transfer

;; Token metadata
(define-data-var token-name (string-ascii 32) "Mental Health Support Credits")
(define-data-var token-symbol (string-ascii 10) "MHSC")
(define-data-var token-decimals uint u6)
(define-data-var token-uri (optional (string-utf8 256)) none)

;; Total supply tracking
(define-data-var total-supply uint u0)
(define-data-var total-burned uint u0)
(define-data-var total-minted uint u0)

;; Account balances
(define-map balances
  { account: principal }
  { 
    balance: uint,
    is-frozen: bool,
    last-transaction-block: uint,
    total-received: uint,
    total-sent: uint
  }
)

;; Account allowances for third-party transfers
(define-map allowances
  { owner: principal, spender: principal }
  { allowance: uint, expires-at-block: (optional uint) }
)

;; Credit transaction history
(define-map transactions
  { tx-id: uint }
  {
    from: principal,
    to: principal,
    amount: uint,
    transaction-type: (string-ascii 16),
    block-height: uint,
    fee-paid: uint,
    memo: (optional (string-ascii 128))
  }
)

;; Transaction counter
(define-data-var transaction-counter uint u0)

;; Account statistics
(define-data-var total-accounts uint u0)
(define-data-var total-transactions uint u0)

;; Daily transfer limits per account
(define-map daily-limits
  { account: principal }
  { 
    daily-limit: uint,
    daily-spent: uint,
    reset-block: uint
  }
)

;; Admin whitelist for special operations
(define-map admins
  { admin: principal }
  { is-admin: bool }
)

;; Provider reward rates
(define-map provider-rates
  { provider: principal }
  {
    base-rate: uint,
    bonus-multiplier: uint,
    is-active: bool
  }
)

;; Initialize contract with initial supply for owner
(define-private (initialize-contract)
  (let
    (
      (initial-supply u1000000) ;; 1 million credits
    )
    (map-set balances
      { account: (var-get contract-owner) }
      {
        balance: initial-supply,
        is-frozen: false,
        last-transaction-block: block-height,
        total-received: initial-supply,
        total-sent: u0
      }
    )
    (var-set total-supply initial-supply)
    (var-set total-minted initial-supply)
    (var-set total-accounts u1)
    (map-set admins { admin: (var-get contract-owner) } { is-admin: true })
    true
  )
)

;; Call initialization
(initialize-contract)

;; Private function to get account balance with default
(define-private (get-balance-or-default (account principal))
  (match (map-get? balances { account: account })
    account-data (get balance account-data)
    u0
  )
)

;; Private function to get account data with defaults
(define-private (get-account-data (account principal))
  (match (map-get? balances { account: account })
    account-data account-data
    {
      balance: u0,
      is-frozen: false,
      last-transaction-block: block-height,
      total-received: u0,
      total-sent: u0
    }
  )
)

;; Private function to record transaction
(define-private (record-transaction (from principal) (to principal) (amount uint) (tx-type (string-ascii 16)) (fee uint) (memo (optional (string-ascii 128))))
  (let
    (
      (tx-id (+ (var-get transaction-counter) u1))
    )
    (map-set transactions
      { tx-id: tx-id }
      {
        from: from,
        to: to,
        amount: amount,
        transaction-type: tx-type,
        block-height: block-height,
        fee-paid: fee,
        memo: memo
      }
    )
    (var-set transaction-counter tx-id)
    (var-set total-transactions (+ (var-get total-transactions) u1))
    tx-id
  )
)

;; Private function to update account after transaction
(define-private (update-account (account principal) (new-balance uint) (received uint) (sent uint))
  (let
    (
      (current-data (get-account-data account))
      (was-zero-balance (is-eq (get balance current-data) u0))
    )
    (map-set balances
      { account: account }
      {
        balance: new-balance,
        is-frozen: (get is-frozen current-data),
        last-transaction-block: block-height,
        total-received: (+ (get total-received current-data) received),
        total-sent: (+ (get total-sent current-data) sent)
      }
    )
    ;; Increment account count if this is a new non-zero balance
    (if (and was-zero-balance (> new-balance u0))
      (var-set total-accounts (+ (var-get total-accounts) u1))
      true
    )
  )
)

;; Public function to transfer credits
(define-public (transfer (amount uint) (to principal) (memo (optional (string-ascii 128))))
  (let
    (
      (caller tx-sender)
      (caller-balance (get-balance-or-default caller))
      (recipient-balance (get-balance-or-default to))
      (caller-data (get-account-data caller))
      (recipient-data (get-account-data to))
      (fee (var-get transfer-fee))
      (total-amount (+ amount fee))
    )
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (not (is-eq caller to)) err-same-sender-recipient)
    (asserts! (>= caller-balance total-amount) err-insufficient-balance)
    (asserts! (not (get is-frozen caller-data)) err-account-frozen)
    (asserts! (not (get is-frozen recipient-data)) err-account-frozen)
    
    ;; Update balances
    (update-account caller (- caller-balance total-amount) u0 amount)
    (update-account to (+ recipient-balance amount) amount u0)
    
    ;; Record transaction
    (record-transaction caller to amount "transfer" fee memo)
    
    ;; Send fee to contract owner if applicable
    (if (> fee u0)
      (let
        (
          (owner (var-get contract-owner))
          (owner-balance (get-balance-or-default owner))
        )
        (update-account owner (+ owner-balance fee) fee u0)
        true
      )
      true
    )
    
    (ok amount)
  )
)

;; Public function to mint new credits (admin only)
(define-public (mint (amount uint) (recipient principal))
  (let
    (
      (caller tx-sender)
      (current-supply (var-get total-supply))
      (recipient-balance (get-balance-or-default recipient))
      (recipient-data (get-account-data recipient))
    )
    (asserts! (is-some (map-get? admins { admin: caller })) err-not-authorized)
    (asserts! (var-get minting-enabled) err-minting-disabled)
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (<= (+ current-supply amount) (var-get max-supply)) (err u211))
    (asserts! (not (get is-frozen recipient-data)) err-account-frozen)
    
    ;; Update recipient balance
    (update-account recipient (+ recipient-balance amount) amount u0)
    
    ;; Update supply
    (var-set total-supply (+ current-supply amount))
    (var-set total-minted (+ (var-get total-minted) amount))
    
    ;; Record transaction
    (record-transaction caller recipient amount "mint" u0 none)
    
    (ok amount)
  )
)

;; Public function to burn credits
(define-public (burn (amount uint))
  (let
    (
      (caller tx-sender)
      (caller-balance (get-balance-or-default caller))
      (current-supply (var-get total-supply))
      (caller-data (get-account-data caller))
    )
    (asserts! (var-get burning-enabled) err-burning-disabled)
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (>= caller-balance amount) err-insufficient-balance)
    (asserts! (not (get is-frozen caller-data)) err-account-frozen)
    
    ;; Update caller balance
    (update-account caller (- caller-balance amount) u0 amount)
    
    ;; Update supply
    (var-set total-supply (- current-supply amount))
    (var-set total-burned (+ (var-get total-burned) amount))
    
    ;; Record transaction
    (record-transaction caller caller amount "burn" u0 none)
    
    (ok amount)
  )
)

;; Public function to approve allowance
(define-public (approve (spender principal) (amount uint) (expires-at-block (optional uint)))
  (let
    (
      (caller tx-sender)
    )
    (asserts! (not (is-eq caller spender)) err-same-sender-recipient)
    (map-set allowances
      { owner: caller, spender: spender }
      { allowance: amount, expires-at-block: expires-at-block }
    )
    (ok amount)
  )
)

;; Public function to transfer from allowance
(define-public (transfer-from (owner principal) (to principal) (amount uint) (memo (optional (string-ascii 128))))
  (let
    (
      (caller tx-sender)
      (allowance-data (unwrap! (map-get? allowances { owner: owner, spender: caller }) err-insufficient-allowance))
      (current-allowance (get allowance allowance-data))
      (owner-balance (get-balance-or-default owner))
      (to-balance (get-balance-or-default to))
      (owner-data (get-account-data owner))
      (to-data (get-account-data to))
    )
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (not (is-eq owner to)) err-same-sender-recipient)
    (asserts! (>= current-allowance amount) err-insufficient-allowance)
    (asserts! (>= owner-balance amount) err-insufficient-balance)
    (asserts! (not (get is-frozen owner-data)) err-account-frozen)
    (asserts! (not (get is-frozen to-data)) err-account-frozen)
    
    ;; Check expiration
    (match (get expires-at-block allowance-data)
      expiry-block (asserts! (< block-height expiry-block) err-insufficient-allowance)
      true
    )
    
    ;; Update allowance
    (map-set allowances
      { owner: owner, spender: caller }
      (merge allowance-data { allowance: (- current-allowance amount) })
    )
    
    ;; Update balances
    (update-account owner (- owner-balance amount) u0 amount)
    (update-account to (+ to-balance amount) amount u0)
    
    ;; Record transaction
    (record-transaction owner to amount "transfer-from" u0 memo)
    
    (ok amount)
  )
)

;; Public function to set provider reward rate (admin only)
(define-public (set-provider-rate (provider principal) (base-rate uint) (bonus-multiplier uint))
  (let
    (
      (caller tx-sender)
    )
    (asserts! (is-some (map-get? admins { admin: caller })) err-not-authorized)
    (map-set provider-rates
      { provider: provider }
      {
        base-rate: base-rate,
        bonus-multiplier: bonus-multiplier,
        is-active: true
      }
    )
    (ok true)
  )
)

;; Public function to freeze/unfreeze account (admin only)
(define-public (set-account-frozen (account principal) (frozen bool))
  (let
    (
      (caller tx-sender)
      (account-data (get-account-data account))
    )
    (asserts! (is-some (map-get? admins { admin: caller })) err-not-authorized)
    (map-set balances
      { account: account }
      (merge account-data { is-frozen: frozen })
    )
    (ok frozen)
  )
)

;; Read-only function to get balance
(define-read-only (get-balance (account principal))
  (get-balance-or-default account)
)

;; Read-only function to get account info
(define-read-only (get-account-info (account principal))
  (map-get? balances { account: account })
)

;; Read-only function to get allowance
(define-read-only (get-allowance (owner principal) (spender principal))
  (match (map-get? allowances { owner: owner, spender: spender })
    allowance-data (get allowance allowance-data)
    u0
  )
)

;; Read-only function to get total supply
(define-read-only (get-total-supply)
  (var-get total-supply)
)

;; Read-only function to get token info
(define-read-only (get-token-info)
  {
    name: (var-get token-name),
    symbol: (var-get token-symbol),
    decimals: (var-get token-decimals),
    uri: (var-get token-uri),
    total-supply: (var-get total-supply),
    max-supply: (var-get max-supply)
  }
)

;; Read-only function to get contract statistics
(define-read-only (get-contract-stats)
  {
    total-supply: (var-get total-supply),
    total-burned: (var-get total-burned),
    total-minted: (var-get total-minted),
    total-accounts: (var-get total-accounts),
    total-transactions: (var-get total-transactions),
    transfer-fee: (var-get transfer-fee)
  }
)

;; Read-only function to get transaction
(define-read-only (get-transaction (tx-id uint))
  (map-get? transactions { tx-id: tx-id })
)

;; Read-only function to get provider rate
(define-read-only (get-provider-rate (provider principal))
  (map-get? provider-rates { provider: provider })
)

;; Admin function to set transfer fee
(define-public (set-transfer-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) err-owner-only)
    (var-set transfer-fee new-fee)
    (ok new-fee)
  )
)

;; Admin function to toggle minting
(define-public (set-minting-enabled (enabled bool))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) err-owner-only)
    (var-set minting-enabled enabled)
    (ok enabled)
  )
)

;; Admin function to toggle burning
(define-public (set-burning-enabled (enabled bool))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) err-owner-only)
    (var-set burning-enabled enabled)
    (ok enabled)
  )
)

;; Admin function to add/remove admin
(define-public (set-admin (admin principal) (is-admin-flag bool))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) err-owner-only)
    (map-set admins { admin: admin } { is-admin: is-admin-flag })
    (ok is-admin-flag)
  )
)

;; Admin function to set max supply
(define-public (set-max-supply (new-max-supply uint))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) err-owner-only)
    (asserts! (>= new-max-supply (var-get total-supply)) (err u212))
    (var-set max-supply new-max-supply)
    (ok new-max-supply)
  )
)

;; Admin function to update contract owner
(define-public (set-contract-owner (new-owner principal))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) err-owner-only)
    (var-set contract-owner new-owner)
    (map-set admins { admin: new-owner } { is-admin: true })
    (ok new-owner)
  )
)
