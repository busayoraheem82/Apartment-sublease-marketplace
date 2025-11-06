;; sublease-coordinator
;; Rental platform enabling secure sublet agreements with landlord approval,
;; credit checks, and payment processing

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-SUBLEASE-NOT-FOUND (err u101))
(define-constant ERR-INVALID-STATUS (err u102))
(define-constant ERR-PAYMENT-NOT-FOUND (err u103))
(define-constant ERR-DISPUTE-NOT-FOUND (err u104))
(define-constant ERR-ALREADY-APPROVED (err u105))
(define-constant ERR-INSUFFICIENT-AMOUNT (err u106))
(define-constant ERR-INVALID-DATE (err u107))
(define-constant ERR-CREDIT-CHECK-FAILED (err u108))
(define-constant ERR-ALREADY-EXISTS (err u109))
(define-constant ERR-NOT-TENANT (err u110))

;; Status constants
(define-constant STATUS-DRAFT "draft")
(define-constant STATUS-SUBMITTED "submitted")
(define-constant STATUS-APPROVED "approved")
(define-constant STATUS-ACTIVE "active")
(define-constant STATUS-COMPLETED "completed")
(define-constant STATUS-CANCELLED "cancelled")
(define-constant STATUS-DISPUTED "disputed")

;; Dispute status
(define-constant DISPUTE-OPEN "open")
(define-constant DISPUTE-RESOLVED "resolved")
(define-constant DISPUTE-TENANT-FAVOR "tenant-favor")
(define-constant DISPUTE-LISTER-FAVOR "lister-favor")

;; Data Variables
(define-data-var sublease-id-counter uint u0)
(define-data-var payment-id-counter uint u0)
(define-data-var dispute-id-counter uint u0)
(define-data-var credit-check-id-counter uint u0)

;; Data Maps

;; Sublease requests map
(define-map subleases
  uint
  {
    lister: principal,
    tenant: (optional principal),
    landlord: principal,
    property-address: (string-ascii 200),
    monthly-rent: uint,
    deposit-amount: uint,
    start-date: uint,
    end-date: uint,
    status: (string-ascii 20),
    credit-check-required: bool,
    credit-check-completed: bool,
    landlord-approved: bool,
    landlord-approval-date: (optional uint),
    created-date: uint,
    terms: (string-ascii 500)
  }
)

;; Credit checks map
(define-map credit-checks
  uint
  {
    sublease-id: uint,
    tenant: principal,
    check-reference: (string-ascii 100),
    score: uint,
    passed: bool,
    verified-by: principal,
    check-date: uint
  }
)

;; Payments map - escrowed rent payments
(define-map payments
  uint
  {
    sublease-id: uint,
    payer: principal,
    amount: uint,
    payment-type: (string-ascii 20),
    payment-date: uint,
    released: bool,
    release-date: (optional uint),
    recipient: (optional principal)
  }
)

;; Disputes map
(define-map disputes
  uint
  {
    sublease-id: uint,
    opened-by: principal,
    reason: (string-ascii 500),
    status: (string-ascii 20),
    opened-date: uint,
    resolution: (optional (string-ascii 500)),
    resolved-date: (optional uint),
    resolved-by: (optional principal),
    outcome: (optional (string-ascii 50))
  }
)

;; Platform administrators
(define-map administrators principal bool)

;; Verified landlords
(define-map verified-landlords principal bool)

;; Read-only functions

(define-read-only (get-sublease (sublease-id uint))
  (map-get? subleases sublease-id)
)

(define-read-only (get-credit-check (check-id uint))
  (map-get? credit-checks check-id)
)

(define-read-only (get-payment (payment-id uint))
  (map-get? payments payment-id)
)

(define-read-only (get-dispute (dispute-id uint))
  (map-get? disputes dispute-id)
)

(define-read-only (get-sublease-counter)
  (var-get sublease-id-counter)
)

(define-read-only (get-payment-counter)
  (var-get payment-id-counter)
)

(define-read-only (get-dispute-counter)
  (var-get dispute-id-counter)
)

(define-read-only (get-credit-check-counter)
  (var-get credit-check-id-counter)
)

(define-read-only (is-administrator (admin principal))
  (default-to false (map-get? administrators admin))
)

(define-read-only (is-verified-landlord (landlord principal))
  (default-to false (map-get? verified-landlords landlord))
)

;; Private functions

(define-private (is-valid-status (status (string-ascii 20)))
  (or
    (is-eq status STATUS-DRAFT)
    (is-eq status STATUS-SUBMITTED)
    (is-eq status STATUS-APPROVED)
    (is-eq status STATUS-ACTIVE)
    (is-eq status STATUS-COMPLETED)
    (is-eq status STATUS-CANCELLED)
  )
)

(define-private (can-transition-status (from (string-ascii 20)) (to (string-ascii 20)))
  (or
    (and (is-eq from STATUS-DRAFT) (is-eq to STATUS-SUBMITTED))
    (and (is-eq from STATUS-SUBMITTED) (is-eq to STATUS-APPROVED))
    (and (is-eq from STATUS-APPROVED) (is-eq to STATUS-ACTIVE))
    (and (is-eq from STATUS-ACTIVE) (is-eq to STATUS-COMPLETED))
    (and (is-eq from STATUS-SUBMITTED) (is-eq to STATUS-CANCELLED))
    (and (is-eq from STATUS-APPROVED) (is-eq to STATUS-CANCELLED))
  )
)

;; Public functions

;; Initialize contract owner as administrator
(begin
  (map-set administrators CONTRACT-OWNER true)
)

;; Create sublease request
(define-public (create-sublease
    (landlord principal)
    (property-address (string-ascii 200))
    (monthly-rent uint)
    (deposit-amount uint)
    (start-date uint)
    (end-date uint)
    (credit-check-required bool)
    (terms (string-ascii 500))
  )
  (let
    (
      (new-sublease-id (+ (var-get sublease-id-counter) u1))
      (caller tx-sender)
    )
    ;; Validate dates
    (asserts! (> end-date start-date) ERR-INVALID-DATE)
    (asserts! (> start-date block-height) ERR-INVALID-DATE)
    ;; Validate amounts
    (asserts! (> monthly-rent u0) ERR-INSUFFICIENT-AMOUNT)
    (asserts! (> deposit-amount u0) ERR-INSUFFICIENT-AMOUNT)
    
    ;; Create sublease request
    (map-set subleases new-sublease-id
      {
        lister: caller,
        tenant: none,
        landlord: landlord,
        property-address: property-address,
        monthly-rent: monthly-rent,
        deposit-amount: deposit-amount,
        start-date: start-date,
        end-date: end-date,
        status: STATUS-DRAFT,
        credit-check-required: credit-check-required,
        credit-check-completed: false,
        landlord-approved: false,
        landlord-approval-date: none,
        created-date: block-height,
        terms: terms
      }
    )
    
    (var-set sublease-id-counter new-sublease-id)
    (ok new-sublease-id)
  )
)

;; Submit sublease for approval
(define-public (submit-sublease (sublease-id uint))
  (let
    (
      (sublease (unwrap! (map-get? subleases sublease-id) ERR-SUBLEASE-NOT-FOUND))
      (caller tx-sender)
    )
    ;; Validate caller is lister
    (asserts! (is-eq caller (get lister sublease)) ERR-NOT-AUTHORIZED)
    ;; Validate current status
    (asserts! (is-eq (get status sublease) STATUS-DRAFT) ERR-INVALID-STATUS)
    
    ;; Update status to submitted
    (map-set subleases sublease-id
      (merge sublease {status: STATUS-SUBMITTED})
    )
    (ok true)
  )
)

;; Landlord approval
(define-public (approve-sublease (sublease-id uint))
  (let
    (
      (sublease (unwrap! (map-get? subleases sublease-id) ERR-SUBLEASE-NOT-FOUND))
      (caller tx-sender)
    )
    ;; Validate caller is landlord
    (asserts! (is-eq caller (get landlord sublease)) ERR-NOT-AUTHORIZED)
    ;; Validate status is submitted
    (asserts! (is-eq (get status sublease) STATUS-SUBMITTED) ERR-INVALID-STATUS)
    ;; Check not already approved
    (asserts! (not (get landlord-approved sublease)) ERR-ALREADY-APPROVED)
    
    ;; Update sublease with approval
    (map-set subleases sublease-id
      (merge sublease {
        status: STATUS-APPROVED,
        landlord-approved: true,
        landlord-approval-date: (some block-height)
      })
    )
    (ok true)
  )
)

;; Tenant applies for sublease
(define-public (apply-as-tenant (sublease-id uint))
  (let
    (
      (sublease (unwrap! (map-get? subleases sublease-id) ERR-SUBLEASE-NOT-FOUND))
      (caller tx-sender)
    )
    ;; Validate status is approved
    (asserts! (is-eq (get status sublease) STATUS-APPROVED) ERR-INVALID-STATUS)
    ;; Validate no tenant assigned
    (asserts! (is-none (get tenant sublease)) ERR-ALREADY-EXISTS)
    ;; Validate caller is not lister
    (asserts! (not (is-eq caller (get lister sublease))) ERR-NOT-AUTHORIZED)
    
    ;; Assign tenant
    (map-set subleases sublease-id
      (merge sublease {tenant: (some caller)})
    )
    (ok true)
  )
)

;; Submit credit check
(define-public (submit-credit-check
    (sublease-id uint)
    (check-reference (string-ascii 100))
    (score uint)
  )
  (let
    (
      (new-check-id (+ (var-get credit-check-id-counter) u1))
      (sublease (unwrap! (map-get? subleases sublease-id) ERR-SUBLEASE-NOT-FOUND))
      (caller tx-sender)
      (tenant (unwrap! (get tenant sublease) ERR-NOT-TENANT))
      (passed (>= score u650))
    )
    ;; Validate caller is administrator
    (asserts! (is-administrator caller) ERR-NOT-AUTHORIZED)
    ;; Validate credit check required
    (asserts! (get credit-check-required sublease) ERR-INVALID-STATUS)
    
    ;; Store credit check
    (map-set credit-checks new-check-id
      {
        sublease-id: sublease-id,
        tenant: tenant,
        check-reference: check-reference,
        score: score,
        passed: passed,
        verified-by: caller,
        check-date: block-height
      }
    )
    
    ;; Update sublease
    (map-set subleases sublease-id
      (merge sublease {credit-check-completed: true})
    )
    
    (var-set credit-check-id-counter new-check-id)
    (ok passed)
  )
)

;; Activate sublease
(define-public (activate-sublease (sublease-id uint))
  (let
    (
      (sublease (unwrap! (map-get? subleases sublease-id) ERR-SUBLEASE-NOT-FOUND))
      (caller tx-sender)
    )
    ;; Validate caller is lister
    (asserts! (is-eq caller (get lister sublease)) ERR-NOT-AUTHORIZED)
    ;; Validate status is approved
    (asserts! (is-eq (get status sublease) STATUS-APPROVED) ERR-INVALID-STATUS)
    ;; Validate tenant assigned
    (asserts! (is-some (get tenant sublease)) ERR-NOT-TENANT)
    ;; If credit check required, verify completed
    (asserts! (or
      (not (get credit-check-required sublease))
      (get credit-check-completed sublease)
    ) ERR-CREDIT-CHECK-FAILED)
    
    ;; Activate sublease
    (map-set subleases sublease-id
      (merge sublease {status: STATUS-ACTIVE})
    )
    (ok true)
  )
)

;; Process payment
(define-public (process-payment
    (sublease-id uint)
    (amount uint)
    (payment-type (string-ascii 20))
  )
  (let
    (
      (new-payment-id (+ (var-get payment-id-counter) u1))
      (sublease (unwrap! (map-get? subleases sublease-id) ERR-SUBLEASE-NOT-FOUND))
      (caller tx-sender)
      (tenant (unwrap! (get tenant sublease) ERR-NOT-TENANT))
    )
    ;; Validate caller is tenant
    (asserts! (is-eq caller tenant) ERR-NOT-AUTHORIZED)
    ;; Validate sublease is active
    (asserts! (is-eq (get status sublease) STATUS-ACTIVE) ERR-INVALID-STATUS)
    ;; Validate amount
    (asserts! (> amount u0) ERR-INSUFFICIENT-AMOUNT)
    
    ;; Record payment (escrowed)
    (map-set payments new-payment-id
      {
        sublease-id: sublease-id,
        payer: caller,
        amount: amount,
        payment-type: payment-type,
        payment-date: block-height,
        released: false,
        release-date: none,
        recipient: none
      }
    )
    
    (var-set payment-id-counter new-payment-id)
    (ok new-payment-id)
  )
)

;; Release payment to lister
(define-public (release-payment (payment-id uint))
  (let
    (
      (payment (unwrap! (map-get? payments payment-id) ERR-PAYMENT-NOT-FOUND))
      (sublease (unwrap! (map-get? subleases (get sublease-id payment)) ERR-SUBLEASE-NOT-FOUND))
      (caller tx-sender)
    )
    ;; Validate caller is administrator or lister
    (asserts! (or
      (is-administrator caller)
      (is-eq caller (get lister sublease))
    ) ERR-NOT-AUTHORIZED)
    ;; Validate payment not already released
    (asserts! (not (get released payment)) ERR-ALREADY-EXISTS)
    
    ;; Release payment
    (map-set payments payment-id
      (merge payment {
        released: true,
        release-date: (some block-height),
        recipient: (some (get lister sublease))
      })
    )
    (ok true)
  )
)

;; Open dispute
(define-public (open-dispute
    (sublease-id uint)
    (reason (string-ascii 500))
  )
  (let
    (
      (new-dispute-id (+ (var-get dispute-id-counter) u1))
      (sublease (unwrap! (map-get? subleases sublease-id) ERR-SUBLEASE-NOT-FOUND))
      (caller tx-sender)
      (tenant (unwrap! (get tenant sublease) ERR-NOT-TENANT))
    )
    ;; Validate caller is lister or tenant
    (asserts! (or
      (is-eq caller (get lister sublease))
      (is-eq caller tenant)
    ) ERR-NOT-AUTHORIZED)
    ;; Validate sublease is active
    (asserts! (is-eq (get status sublease) STATUS-ACTIVE) ERR-INVALID-STATUS)
    
    ;; Create dispute
    (map-set disputes new-dispute-id
      {
        sublease-id: sublease-id,
        opened-by: caller,
        reason: reason,
        status: DISPUTE-OPEN,
        opened-date: block-height,
        resolution: none,
        resolved-date: none,
        resolved-by: none,
        outcome: none
      }
    )
    
    ;; Update sublease status
    (map-set subleases sublease-id
      (merge sublease {status: STATUS-DISPUTED})
    )
    
    (var-set dispute-id-counter new-dispute-id)
    (ok new-dispute-id)
  )
)

;; Resolve dispute
(define-public (resolve-dispute
    (dispute-id uint)
    (resolution (string-ascii 500))
    (outcome (string-ascii 50))
  )
  (let
    (
      (dispute (unwrap! (map-get? disputes dispute-id) ERR-DISPUTE-NOT-FOUND))
      (sublease (unwrap! (map-get? subleases (get sublease-id dispute)) ERR-SUBLEASE-NOT-FOUND))
      (caller tx-sender)
    )
    ;; Validate caller is administrator
    (asserts! (is-administrator caller) ERR-NOT-AUTHORIZED)
    ;; Validate dispute is open
    (asserts! (is-eq (get status dispute) DISPUTE-OPEN) ERR-INVALID-STATUS)
    
    ;; Resolve dispute
    (map-set disputes dispute-id
      (merge dispute {
        status: DISPUTE-RESOLVED,
        resolution: (some resolution),
        resolved-date: (some block-height),
        resolved-by: (some caller),
        outcome: (some outcome)
      })
    )
    
    ;; Return sublease to active if resolved
    (map-set subleases (get sublease-id dispute)
      (merge sublease {status: STATUS-ACTIVE})
    )
    
    (ok true)
  )
)

;; Complete sublease
(define-public (complete-sublease (sublease-id uint))
  (let
    (
      (sublease (unwrap! (map-get? subleases sublease-id) ERR-SUBLEASE-NOT-FOUND))
      (caller tx-sender)
    )
    ;; Validate caller is lister
    (asserts! (is-eq caller (get lister sublease)) ERR-NOT-AUTHORIZED)
    ;; Validate status is active
    (asserts! (is-eq (get status sublease) STATUS-ACTIVE) ERR-INVALID-STATUS)
    ;; Validate end date passed
    (asserts! (>= block-height (get end-date sublease)) ERR-INVALID-DATE)
    
    ;; Complete sublease
    (map-set subleases sublease-id
      (merge sublease {status: STATUS-COMPLETED})
    )
    (ok true)
  )
)

;; Cancel sublease
(define-public (cancel-sublease (sublease-id uint))
  (let
    (
      (sublease (unwrap! (map-get? subleases sublease-id) ERR-SUBLEASE-NOT-FOUND))
      (caller tx-sender)
    )
    ;; Validate caller is lister or administrator
    (asserts! (or
      (is-eq caller (get lister sublease))
      (is-administrator caller)
    ) ERR-NOT-AUTHORIZED)
    ;; Validate can cancel from current status
    (asserts! (or
      (is-eq (get status sublease) STATUS-SUBMITTED)
      (is-eq (get status sublease) STATUS-APPROVED)
    ) ERR-INVALID-STATUS)
    
    ;; Cancel sublease
    (map-set subleases sublease-id
      (merge sublease {status: STATUS-CANCELLED})
    )
    (ok true)
  )
)

;; Add administrator
(define-public (add-administrator (admin principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (map-set administrators admin true)
    (ok true)
  )
)

;; Remove administrator
(define-public (remove-administrator (admin principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (map-set administrators admin false)
    (ok true)
  )
)

;; Add verified landlord
(define-public (add-verified-landlord (landlord principal))
  (begin
    (asserts! (is-administrator tx-sender) ERR-NOT-AUTHORIZED)
    (map-set verified-landlords landlord true)
    (ok true)
  )
)

;; Remove verified landlord
(define-public (remove-verified-landlord (landlord principal))
  (begin
    (asserts! (is-administrator tx-sender) ERR-NOT-AUTHORIZED)
    (map-set verified-landlords landlord false)
    (ok true)
  )
)

