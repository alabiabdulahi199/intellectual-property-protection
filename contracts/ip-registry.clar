;; IP Registry Smart Contract
;; Comprehensive intellectual property protection platform for timestamped proof-of-creation,
;; licensing management, usage rights tracking, and automated royalty distributions

;; Constants
(define-constant ERR-NOT-FOUND (err u404))
(define-constant ERR-UNAUTHORIZED (err u401))
(define-constant ERR-INVALID-INPUT (err u422))
(define-constant ERR-ASSET-EXISTS (err u409))
(define-constant ERR-INVALID-ASSET-TYPE (err u410))
(define-constant ERR-LICENSE-EXPIRED (err u411))
(define-constant ERR-INSUFFICIENT-FUNDS (err u402))
(define-constant ERR-INVALID-ROYALTY-RATE (err u412))
(define-constant ERR-ASSET-INACTIVE (err u413))
(define-constant ERR-LICENSE-INACTIVE (err u414))

(define-constant CONTRACT-OWNER tx-sender)
(define-constant MAX-ROYALTY-RATE u10000) ;; 100% in basis points
(define-constant MAX-TITLE-LENGTH u200)
(define-constant MAX-DESCRIPTION-LENGTH u1000)

;; Valid IP asset types
(define-constant ASSET-TYPES 
  (list 
    "patent"
    "copyright"
    "trademark"
    "trade-secret"
    "software"
    "creative-work"
    "photograph"
    "music"
    "literature"
    "design"
  )
)

;; License types
(define-constant LICENSE-TYPES
  (list
    "exclusive"
    "non-exclusive"
    "creative-commons"
    "royalty-free"
    "subscription"
    "one-time"
  )
)

;; Data Structures

;; IP Asset registry
(define-map ip-assets
  { asset-id: uint }
  {
    creator: principal,
    current-owner: principal,
    asset-type: (string-ascii 13),
    title: (string-ascii 200),
    description: (string-ascii 1000),
    creation-timestamp: uint,
    registration-timestamp: uint,
    content-hash: (buff 32),
    is-active: bool,
    total-licenses: uint,
    total-revenue: uint
  }
)

;; License agreements
(define-map license-agreements
  { license-id: uint }
  {
    asset-id: uint,
    licensor: principal,
    licensee: principal,
    license-type: (string-ascii 16),
    royalty-rate: uint, ;; in basis points (1% = 100)
    upfront-payment: uint,
    start-date: uint,
    end-date: (optional uint),
    territory: (string-ascii 100),
    usage-terms: (string-ascii 500),
    is-active: bool,
    total-payments: uint
  }
)

;; IP ownership transfers
(define-map ownership-transfers
  { transfer-id: uint }
  {
    asset-id: uint,
    from-owner: principal,
    to-owner: principal,
    transfer-price: uint,
    timestamp: uint,
    transfer-terms: (string-ascii 300)
  }
)

;; Royalty payments tracking
(define-map royalty-payments
  { payment-id: uint }
  {
    license-id: uint,
    asset-id: uint,
    payer: principal,
    recipient: principal,
    amount: uint,
    timestamp: uint,
    usage-period: (string-ascii 50)
  }
)

;; IP portfolio management
(define-map user-portfolios
  { user: principal }
  {
    total-assets: uint,
    total-licenses-granted: uint,
    total-licenses-received: uint,
    total-revenue-earned: uint,
    total-royalties-paid: uint
  }
)

;; Usage rights and permissions
(define-map usage-permissions
  { permission-id: uint }
  {
    asset-id: uint,
    license-id: uint,
    permission-type: (string-ascii 50),
    granted-to: principal,
    start-date: uint,
    end-date: (optional uint),
    is-active: bool
  }
)

;; Global counters
(define-data-var next-asset-id uint u1)
(define-data-var next-license-id uint u1)
(define-data-var next-transfer-id uint u1)
(define-data-var next-payment-id uint u1)
(define-data-var next-permission-id uint u1)
(define-data-var total-assets uint u0)
(define-data-var total-licenses uint u0)

;; Private Functions

;; Validate asset type
(define-private (is-valid-asset-type (asset-type (string-ascii 13)))
  (is-some (index-of ASSET-TYPES asset-type))
)

;; Validate license type
(define-private (is-valid-license-type (license-type (string-ascii 16)))
  (is-some (index-of LICENSE-TYPES license-type))
)

;; Check if asset exists and is active
(define-private (is-active-asset (asset-id uint))
  (match (map-get? ip-assets { asset-id: asset-id })
    asset (get is-active asset)
    false
  )
)

;; Check if user owns asset
(define-private (owns-asset (asset-id uint) (user principal))
  (match (map-get? ip-assets { asset-id: asset-id })
    asset (is-eq (get current-owner asset) user)
    false
  )
)

;; Update user portfolio statistics
(define-private (update-user-portfolio (user principal) (assets-delta int) (revenue-delta uint))
  (let
    (
      (current-portfolio (default-to 
        { total-assets: u0, total-licenses-granted: u0, total-licenses-received: u0, total-revenue-earned: u0, total-royalties-paid: u0 }
        (map-get? user-portfolios { user: user })
      ))
    )
    (map-set user-portfolios
      { user: user }
      (merge current-portfolio {
        total-assets: (if (>= assets-delta 0) 
                        (+ (get total-assets current-portfolio) (to-uint assets-delta))
                        (- (get total-assets current-portfolio) (to-uint (- assets-delta)))),
        total-revenue-earned: (+ (get total-revenue-earned current-portfolio) revenue-delta)
      })
    )
  )
)

;; Calculate royalty payment
(define-private (calculate-royalty (usage-amount uint) (royalty-rate uint))
  (/ (* usage-amount royalty-rate) u10000)
)

;; Public Functions

;; Register IP asset
(define-public (register-ip-asset
    (asset-type (string-ascii 13))
    (title (string-ascii 200))
    (description (string-ascii 1000))
    (content-hash (buff 32))
    (creation-timestamp uint)
  )
  (let
    (
      (asset-id (var-get next-asset-id))
      (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
    )
    (asserts! (is-valid-asset-type asset-type) ERR-INVALID-ASSET-TYPE)
    (asserts! (> (len title) u0) ERR-INVALID-INPUT)
    (asserts! (> (len description) u0) ERR-INVALID-INPUT)
    (asserts! (<= creation-timestamp current-time) ERR-INVALID-INPUT)
    
    ;; Create IP asset record
    (map-set ip-assets
      { asset-id: asset-id }
      {
        creator: tx-sender,
        current-owner: tx-sender,
        asset-type: asset-type,
        title: title,
        description: description,
        creation-timestamp: creation-timestamp,
        registration-timestamp: current-time,
        content-hash: content-hash,
        is-active: true,
        total-licenses: u0,
        total-revenue: u0
      }
    )
    
    ;; Update user portfolio
    (update-user-portfolio tx-sender 1 u0)
    
    ;; Update global counters
    (var-set next-asset-id (+ asset-id u1))
    (var-set total-assets (+ (var-get total-assets) u1))
    
    (ok asset-id)
  )
)

;; Create license agreement
(define-public (create-license-agreement
    (asset-id uint)
    (licensee principal)
    (license-type (string-ascii 16))
    (royalty-rate uint)
    (upfront-payment uint)
    (end-date (optional uint))
    (territory (string-ascii 100))
    (usage-terms (string-ascii 500))
  )
  (let
    (
      (license-id (var-get next-license-id))
      (asset (unwrap! (map-get? ip-assets { asset-id: asset-id }) ERR-NOT-FOUND))
      (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
    )
    (asserts! (owns-asset asset-id tx-sender) ERR-UNAUTHORIZED)
    (asserts! (get is-active asset) ERR-ASSET-INACTIVE)
    (asserts! (is-valid-license-type license-type) ERR-INVALID-INPUT)
    (asserts! (<= royalty-rate MAX-ROYALTY-RATE) ERR-INVALID-ROYALTY-RATE)
    (asserts! (> (len territory) u0) ERR-INVALID-INPUT)
    
    ;; Handle upfront payment if specified
    (if (> upfront-payment u0)
      (try! (stx-transfer? upfront-payment licensee tx-sender))
      true
    )
    
    ;; Create license agreement
    (map-set license-agreements
      { license-id: license-id }
      {
        asset-id: asset-id,
        licensor: tx-sender,
        licensee: licensee,
        license-type: license-type,
        royalty-rate: royalty-rate,
        upfront-payment: upfront-payment,
        start-date: current-time,
        end-date: end-date,
        territory: territory,
        usage-terms: usage-terms,
        is-active: true,
        total-payments: upfront-payment
      }
    )
    
    ;; Update asset license count
    (map-set ip-assets
      { asset-id: asset-id }
      (merge asset {
        total-licenses: (+ (get total-licenses asset) u1),
        total-revenue: (+ (get total-revenue asset) upfront-payment)
      })
    )
    
    ;; Update counters
    (var-set next-license-id (+ license-id u1))
    (var-set total-licenses (+ (var-get total-licenses) u1))
    
    (ok license-id)
  )
)

;; Transfer IP ownership
(define-public (transfer-ip-ownership
    (asset-id uint)
    (new-owner principal)
    (transfer-price uint)
    (transfer-terms (string-ascii 300))
  )
  (let
    (
      (transfer-id (var-get next-transfer-id))
      (asset (unwrap! (map-get? ip-assets { asset-id: asset-id }) ERR-NOT-FOUND))
      (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
    )
    (asserts! (owns-asset asset-id tx-sender) ERR-UNAUTHORIZED)
    (asserts! (get is-active asset) ERR-ASSET-INACTIVE)
    (asserts! (not (is-eq tx-sender new-owner)) ERR-INVALID-INPUT)
    
    ;; Handle payment if specified
    (if (> transfer-price u0)
      (try! (stx-transfer? transfer-price new-owner tx-sender))
      true
    )
    
    ;; Record ownership transfer
    (map-set ownership-transfers
      { transfer-id: transfer-id }
      {
        asset-id: asset-id,
        from-owner: tx-sender,
        to-owner: new-owner,
        transfer-price: transfer-price,
        timestamp: current-time,
        transfer-terms: transfer-terms
      }
    )
    
    ;; Update asset ownership
    (map-set ip-assets
      { asset-id: asset-id }
      (merge asset { current-owner: new-owner })
    )
    
    ;; Update portfolio statistics
    (update-user-portfolio tx-sender -1 u0)
    (update-user-portfolio new-owner 1 u0)
    
    ;; Update transfer counter
    (var-set next-transfer-id (+ transfer-id u1))
    
    (ok transfer-id)
  )
)

;; Pay royalties
(define-public (pay-royalties
    (license-id uint)
    (usage-amount uint)
    (usage-period (string-ascii 50))
  )
  (let
    (
      (payment-id (var-get next-payment-id))
      (license (unwrap! (map-get? license-agreements { license-id: license-id }) ERR-NOT-FOUND))
      (asset (unwrap! (map-get? ip-assets { asset-id: (get asset-id license) }) ERR-NOT-FOUND))
      (royalty-amount (calculate-royalty usage-amount (get royalty-rate license)))
      (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
    )
    (asserts! (is-eq tx-sender (get licensee license)) ERR-UNAUTHORIZED)
    (asserts! (get is-active license) ERR-LICENSE-INACTIVE)
    (asserts! (> usage-amount u0) ERR-INVALID-INPUT)
    
    ;; Check license expiry
    (match (get end-date license)
      expiry (asserts! (<= current-time expiry) ERR-LICENSE-EXPIRED)
      true
    )
    
    ;; Transfer royalty payment
    (try! (stx-transfer? royalty-amount tx-sender (get current-owner asset)))
    
    ;; Record royalty payment
    (map-set royalty-payments
      { payment-id: payment-id }
      {
        license-id: license-id,
        asset-id: (get asset-id license),
        payer: tx-sender,
        recipient: (get current-owner asset),
        amount: royalty-amount,
        timestamp: current-time,
        usage-period: usage-period
      }
    )
    
    ;; Update license payment totals
    (map-set license-agreements
      { license-id: license-id }
      (merge license { total-payments: (+ (get total-payments license) royalty-amount) })
    )
    
    ;; Update asset revenue
    (map-set ip-assets
      { asset-id: (get asset-id license) }
      (merge asset { total-revenue: (+ (get total-revenue asset) royalty-amount) })
    )
    
    ;; Update payment counter
    (var-set next-payment-id (+ payment-id u1))
    
    (ok payment-id)
  )
)

;; Grant usage permission
(define-public (grant-usage-permission
    (asset-id uint)
    (license-id uint)
    (permission-type (string-ascii 50))
    (granted-to principal)
    (end-date (optional uint))
  )
  (let
    (
      (permission-id (var-get next-permission-id))
      (asset (unwrap! (map-get? ip-assets { asset-id: asset-id }) ERR-NOT-FOUND))
      (license (unwrap! (map-get? license-agreements { license-id: license-id }) ERR-NOT-FOUND))
      (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
    )
    (asserts! (or (owns-asset asset-id tx-sender) (is-eq tx-sender (get licensor license))) ERR-UNAUTHORIZED)
    (asserts! (get is-active asset) ERR-ASSET-INACTIVE)
    (asserts! (get is-active license) ERR-LICENSE-INACTIVE)
    (asserts! (is-eq asset-id (get asset-id license)) ERR-INVALID-INPUT)
    
    ;; Create usage permission
    (map-set usage-permissions
      { permission-id: permission-id }
      {
        asset-id: asset-id,
        license-id: license-id,
        permission-type: permission-type,
        granted-to: granted-to,
        start-date: current-time,
        end-date: end-date,
        is-active: true
      }
    )
    
    ;; Update permission counter
    (var-set next-permission-id (+ permission-id u1))
    
    (ok permission-id)
  )
)

;; Read-only Functions

;; Get IP asset information
(define-read-only (get-ip-asset (asset-id uint))
  (map-get? ip-assets { asset-id: asset-id })
)

;; Get license agreement
(define-read-only (get-license-agreement (license-id uint))
  (map-get? license-agreements { license-id: license-id })
)

;; Get ownership transfer record
(define-read-only (get-ownership-transfer (transfer-id uint))
  (map-get? ownership-transfers { transfer-id: transfer-id })
)

;; Get royalty payment record
(define-read-only (get-royalty-payment (payment-id uint))
  (map-get? royalty-payments { payment-id: payment-id })
)

;; Get user portfolio
(define-read-only (get-user-portfolio (user principal))
  (map-get? user-portfolios { user: user })
)

;; Get usage permission
(define-read-only (get-usage-permission (permission-id uint))
  (map-get? usage-permissions { permission-id: permission-id })
)

;; Verify IP ownership
(define-read-only (verify-ip-ownership (asset-id uint) (claimed-owner principal))
  (match (map-get? ip-assets { asset-id: asset-id })
    asset (ok {
      is-owner: (is-eq (get current-owner asset) claimed-owner),
      current-owner: (get current-owner asset),
      is-active: (get is-active asset)
    })
    ERR-NOT-FOUND
  )
)

;; Get platform statistics
(define-read-only (get-platform-stats)
  (ok {
    total-assets: (var-get total-assets),
    total-licenses: (var-get total-licenses),
    total-transfers: (- (var-get next-transfer-id) u1),
    total-payments: (- (var-get next-payment-id) u1)
  })
)

;; Check asset validity
(define-read-only (check-asset-validity (asset-id uint))
  (ok {
    exists: (is-some (map-get? ip-assets { asset-id: asset-id })),
    is-active: (is-active-asset asset-id)
  })
)
