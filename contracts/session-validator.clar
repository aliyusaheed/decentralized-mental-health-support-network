;; session-validator
;; Mental health session coordination and validation contract

;; Constants for error codes
(define-constant err-owner-only (err u100))
(define-constant err-not-authorized (err u101))
(define-constant err-provider-not-found (err u102))
(define-constant err-client-not-found (err u103))
(define-constant err-session-not-found (err u104))
(define-constant err-session-already-exists (err u105))
(define-constant err-invalid-session-state (err u106))
(define-constant err-invalid-duration (err u107))
(define-constant err-provider-already-registered (err u108))
(define-constant err-client-already-enrolled (err u109))
(define-constant err-insufficient-balance (err u110))

;; Contract owner
(define-data-var contract-owner principal tx-sender)

;; Session status constants
(define-constant session-scheduled u0)
(define-constant session-in-progress u1)
(define-constant session-completed u2)
(define-constant session-cancelled u3)
(define-constant session-finalized u4)

;; Provider registry with specializations and rates
(define-map providers
  { provider: principal }
  {
    name: (string-ascii 64),
    specialization: (string-ascii 32),
    hourly-rate: uint,
    is-active: bool,
    total-sessions: uint,
    rating-sum: uint,
    rating-count: uint,
    registration-block: uint
  }
)

;; Client enrollment registry
(define-map clients
  { client: principal }
  {
    name: (string-ascii 64),
    enrollment-block: uint,
    is-active: bool,
    total-sessions: uint,
    total-spent: uint
  }
)

;; Session records
(define-map sessions
  { session-id: uint }
  {
    client: principal,
    provider: principal,
    scheduled-time: uint,
    duration-minutes: uint,
    status: uint,
    session-notes: (string-ascii 256),
    client-rating: (optional uint),
    provider-feedback: (string-ascii 128),
    created-block: uint,
    completed-block: (optional uint)
  }
)

;; Session counter for unique IDs
(define-data-var session-counter uint u0)

;; Total sessions statistics
(define-data-var total-sessions uint u0)
(define-data-var total-providers uint u0)
(define-data-var total-clients uint u0)

;; Provider session mapping for quick lookup
(define-map provider-sessions
  { provider: principal, session-id: uint }
  { exists: bool }
)

;; Client session mapping for quick lookup
(define-map client-sessions
  { client: principal, session-id: uint }
  { exists: bool }
)

;; Public function to register a provider
(define-public (register-provider (name (string-ascii 64)) (specialization (string-ascii 32)) (hourly-rate uint))
  (let
    (
      (caller tx-sender)
      (existing-provider (map-get? providers { provider: caller }))
    )
    (asserts! (is-none existing-provider) err-provider-already-registered)
    (asserts! (> hourly-rate u0) (err u111))
    (asserts! (> (len name) u0) (err u112))
    (map-set providers
      { provider: caller }
      {
        name: name,
        specialization: specialization,
        hourly-rate: hourly-rate,
        is-active: true,
        total-sessions: u0,
        rating-sum: u0,
        rating-count: u0,
        registration-block: block-height
      }
    )
    (var-set total-providers (+ (var-get total-providers) u1))
    (ok true)
  )
)

;; Public function to enroll a client
(define-public (enroll-client (name (string-ascii 64)))
  (let
    (
      (caller tx-sender)
      (existing-client (map-get? clients { client: caller }))
    )
    (asserts! (is-none existing-client) err-client-already-enrolled)
    (asserts! (> (len name) u0) (err u113))
    (map-set clients
      { client: caller }
      {
        name: name,
        enrollment-block: block-height,
        is-active: true,
        total-sessions: u0,
        total-spent: u0
      }
    )
    (var-set total-clients (+ (var-get total-clients) u1))
    (ok true)
  )
)

;; Public function to schedule a session
(define-public (schedule-session (provider principal) (scheduled-time uint) (duration-minutes uint))
  (let
    (
      (caller tx-sender)
      (session-id (+ (var-get session-counter) u1))
      (provider-info (unwrap! (map-get? providers { provider: provider }) err-provider-not-found))
      (client-info (unwrap! (map-get? clients { client: caller }) err-client-not-found))
    )
    (asserts! (get is-active provider-info) err-not-authorized)
    (asserts! (get is-active client-info) err-not-authorized)
    (asserts! (> duration-minutes u0) err-invalid-duration)
    (asserts! (>= scheduled-time block-height) (err u114))
    
    ;; Create session record
    (map-set sessions
      { session-id: session-id }
      {
        client: caller,
        provider: provider,
        scheduled-time: scheduled-time,
        duration-minutes: duration-minutes,
        status: session-scheduled,
        session-notes: "",
        client-rating: none,
        provider-feedback: "",
        created-block: block-height,
        completed-block: none
      }
    )
    
    ;; Add to lookup maps
    (map-set provider-sessions { provider: provider, session-id: session-id } { exists: true })
    (map-set client-sessions { client: caller, session-id: session-id } { exists: true })
    
    ;; Update counters
    (var-set session-counter session-id)
    (var-set total-sessions (+ (var-get total-sessions) u1))
    
    (ok session-id)
  )
)

;; Public function to start a session (provider only)
(define-public (start-session (session-id uint))
  (let
    (
      (caller tx-sender)
      (session-info (unwrap! (map-get? sessions { session-id: session-id }) err-session-not-found))
    )
    (asserts! (is-eq caller (get provider session-info)) err-not-authorized)
    (asserts! (is-eq (get status session-info) session-scheduled) err-invalid-session-state)
    
    (map-set sessions
      { session-id: session-id }
      (merge session-info { status: session-in-progress })
    )
    (ok true)
  )
)

;; Public function to complete a session (provider only)
(define-public (complete-session (session-id uint) (session-notes (string-ascii 256)))
  (let
    (
      (caller tx-sender)
      (session-info (unwrap! (map-get? sessions { session-id: session-id }) err-session-not-found))
    )
    (asserts! (is-eq caller (get provider session-info)) err-not-authorized)
    (asserts! (is-eq (get status session-info) session-in-progress) err-invalid-session-state)
    
    (map-set sessions
      { session-id: session-id }
      (merge session-info {
        status: session-completed,
        session-notes: session-notes,
        completed-block: (some block-height)
      })
    )
    (ok true)
  )
)

;; Public function to rate a session (client only)
(define-public (rate-session (session-id uint) (rating uint))
  (let
    (
      (caller tx-sender)
      (session-info (unwrap! (map-get? sessions { session-id: session-id }) err-session-not-found))
      (provider-info (unwrap! (map-get? providers { provider: (get provider session-info) }) err-provider-not-found))
    )
    (asserts! (is-eq caller (get client session-info)) err-not-authorized)
    (asserts! (is-eq (get status session-info) session-completed) err-invalid-session-state)
    (asserts! (<= rating u5) (err u115))
    (asserts! (>= rating u1) (err u116))
    (asserts! (is-none (get client-rating session-info)) (err u117))
    
    ;; Update session with rating
    (map-set sessions
      { session-id: session-id }
      (merge session-info { client-rating: (some rating) })
    )
    
    ;; Update provider rating statistics
    (map-set providers
      { provider: (get provider session-info) }
      (merge provider-info {
        rating-sum: (+ (get rating-sum provider-info) rating),
        rating-count: (+ (get rating-count provider-info) u1)
      })
    )
    
    (ok true)
  )
)

;; Public function to finalize a session (contract owner only)
(define-public (finalize-session (session-id uint))
  (let
    (
      (caller tx-sender)
      (session-info (unwrap! (map-get? sessions { session-id: session-id }) err-session-not-found))
    )
    (asserts! (is-eq caller (var-get contract-owner)) err-owner-only)
    (asserts! (is-eq (get status session-info) session-completed) err-invalid-session-state)
    
    (map-set sessions
      { session-id: session-id }
      (merge session-info { status: session-finalized })
    )
    (ok true)
  )
)

;; Public function to cancel a session
(define-public (cancel-session (session-id uint))
  (let
    (
      (caller tx-sender)
      (session-info (unwrap! (map-get? sessions { session-id: session-id }) err-session-not-found))
    )
    (asserts! (or
                (is-eq caller (get client session-info))
                (is-eq caller (get provider session-info))
                (is-eq caller (var-get contract-owner)))
              err-not-authorized)
    (asserts! (< (get status session-info) session-completed) err-invalid-session-state)
    
    (map-set sessions
      { session-id: session-id }
      (merge session-info { status: session-cancelled })
    )
    (ok true)
  )
)

;; Read-only function to get provider information
(define-read-only (get-provider (provider principal))
  (map-get? providers { provider: provider })
)

;; Read-only function to get client information
(define-read-only (get-client (client principal))
  (map-get? clients { client: client })
)

;; Read-only function to get session information
(define-read-only (get-session (session-id uint))
  (map-get? sessions { session-id: session-id })
)

;; Read-only function to get provider's average rating
(define-read-only (get-provider-rating (provider principal))
  (match (map-get? providers { provider: provider })
    provider-info
      (if (> (get rating-count provider-info) u0)
        (some (/ (get rating-sum provider-info) (get rating-count provider-info)))
        none)
    none
  )
)

;; Read-only function to get contract statistics
(define-read-only (get-contract-stats)
  {
    total-sessions: (var-get total-sessions),
    total-providers: (var-get total-providers),
    total-clients: (var-get total-clients),
    session-counter: (var-get session-counter)
  }
)

;; Read-only function to check if a session exists for a provider
(define-read-only (provider-has-session (provider principal) (session-id uint))
  (is-some (map-get? provider-sessions { provider: provider, session-id: session-id }))
)

;; Read-only function to check if a session exists for a client
(define-read-only (client-has-session (client principal) (session-id uint))
  (is-some (map-get? client-sessions { client: client, session-id: session-id }))
)

;; Admin function to update contract owner
(define-public (set-contract-owner (new-owner principal))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) err-owner-only)
    (var-set contract-owner new-owner)
    (ok true)
  )
)

;; Admin function to deactivate a provider
(define-public (deactivate-provider (provider principal))
  (let
    (
      (caller tx-sender)
      (provider-info (unwrap! (map-get? providers { provider: provider }) err-provider-not-found))
    )
    (asserts! (is-eq caller (var-get contract-owner)) err-owner-only)
    (map-set providers
      { provider: provider }
      (merge provider-info { is-active: false })
    )
    (ok true)
  )
)


;; title: session-validator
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

