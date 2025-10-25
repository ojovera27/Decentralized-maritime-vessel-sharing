;; Vessel Capacity Optimizer Smart Contract
;; Maritime vessel capacity sharing platform for shipping companies

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-amount (err u103))
(define-constant err-invalid-status (err u104))
(define-constant err-insufficient-capacity (err u105))
(define-constant err-already-booked (err u106))
(define-constant err-not-departed (err u107))
(define-constant err-already-delivered (err u108))
(define-constant err-booking-not-active (err u109))

;; Data Variables
(define-data-var capacity-nonce uint u0)
(define-data-var booking-nonce uint u0)
(define-data-var dispute-nonce uint u0)
(define-data-var platform-fee-percentage uint u3) ;; 3% platform fee

;; Data Maps

;; Capacity Listings
(define-map capacity-listings
  { listing-id: uint }
  {
    operator: principal,
    vessel-id: (string-ascii 50),
    route: (string-ascii 100),
    available-capacity: uint,
    total-capacity: uint,
    price-per-unit: uint,
    departure-height: uint,
    estimated-arrival: uint,
    status: (string-ascii 20),
    created-at: uint
  }
)

;; Booking Records
(define-map bookings
  { booking-id: uint }
  {
    listing-id: uint,
    shipper: principal,
    capacity-booked: uint,
    total-price: uint,
    escrow-amount: uint,
    status: (string-ascii 20),
    booked-at: uint,
    loaded-at: (optional uint),
    delivered-at: (optional uint)
  }
)

;; Shipment Tracking
(define-map shipment-tracking
  { booking-id: uint }
  {
    loading-confirmed: bool,
    departure-confirmed: bool,
    in-transit: bool,
    arrival-confirmed: bool,
    delivery-confirmed: bool,
    last-update: uint
  }
)

;; Operator Profiles
(define-map operators
  { operator: principal }
  {
    total-listings: uint,
    total-bookings-received: uint,
    total-capacity-shared: uint,
    total-rating: uint,
    rating-count: uint,
    is-verified: bool
  }
)

;; Shipper Profiles
(define-map shippers
  { shipper: principal }
  {
    total-bookings: uint,
    total-capacity-used: uint,
    total-rating: uint,
    rating-count: uint,
    is-verified: bool
  }
)

;; Disputes
(define-map disputes
  { dispute-id: uint }
  {
    booking-id: uint,
    initiator: principal,
    reason: (string-ascii 500),
    status: (string-ascii 20),
    created-at: uint,
    resolved-at: (optional uint)
  }
)

;; Escrow Tracking
(define-map escrow-balances
  { booking-id: uint }
  { amount: uint }
)

;; Read-only functions

(define-read-only (get-capacity-listing (listing-id uint))
  (map-get? capacity-listings { listing-id: listing-id })
)

(define-read-only (get-booking (booking-id uint))
  (map-get? bookings { booking-id: booking-id })
)

(define-read-only (get-shipment-tracking (booking-id uint))
  (map-get? shipment-tracking { booking-id: booking-id })
)

(define-read-only (get-operator-profile (operator principal))
  (map-get? operators { operator: operator })
)

(define-read-only (get-shipper-profile (shipper principal))
  (map-get? shippers { shipper: shipper })
)

(define-read-only (get-dispute (dispute-id uint))
  (map-get? disputes { dispute-id: dispute-id })
)

(define-read-only (get-capacity-count)
  (var-get capacity-nonce)
)

(define-read-only (get-booking-count)
  (var-get booking-nonce)
)

(define-read-only (calculate-total-price (price-per-unit uint) (capacity uint))
  (* price-per-unit capacity)
)

(define-read-only (calculate-platform-fee (total-price uint))
  (/ (* total-price (var-get platform-fee-percentage)) u100)
)

(define-read-only (get-operator-rating (operator principal))
  (match (map-get? operators { operator: operator })
    profile
      (if (> (get rating-count profile) u0)
        (ok (/ (get total-rating profile) (get rating-count profile)))
        (ok u0)
      )
    (ok u0)
  )
)

(define-read-only (get-shipper-rating (shipper principal))
  (match (map-get? shippers { shipper: shipper })
    profile
      (if (> (get rating-count profile) u0)
        (ok (/ (get total-rating profile) (get rating-count profile)))
        (ok u0)
      )
    (ok u0)
  )
)

;; Private functions

(define-private (initialize-operator (operator principal))
  (match (map-get? operators { operator: operator })
    profile true
    (begin
      (map-set operators
        { operator: operator }
        {
          total-listings: u0,
          total-bookings-received: u0,
          total-capacity-shared: u0,
          total-rating: u0,
          rating-count: u0,
          is-verified: false
        }
      )
      true
    )
  )
)

(define-private (initialize-shipper (shipper principal))
  (match (map-get? shippers { shipper: shipper })
    profile true
    (begin
      (map-set shippers
        { shipper: shipper }
        {
          total-bookings: u0,
          total-capacity-used: u0,
          total-rating: u0,
          rating-count: u0,
          is-verified: false
        }
      )
      true
    )
  )
)

(define-private (initialize-shipment-tracking (booking-id uint))
  (map-set shipment-tracking
    { booking-id: booking-id }
    {
      loading-confirmed: false,
      departure-confirmed: false,
      in-transit: false,
      arrival-confirmed: false,
      delivery-confirmed: false,
      last-update: block-height
    }
  )
)

;; Public functions

;; List available capacity
(define-public (list-capacity
    (vessel-id (string-ascii 50))
    (route (string-ascii 100))
    (total-capacity uint)
    (price-per-unit uint)
    (departure-height uint)
    (estimated-arrival uint)
  )
  (let
    (
      (listing-id (+ (var-get capacity-nonce) u1))
      (operator tx-sender)
    )
    (asserts! (> total-capacity u0) err-invalid-amount)
    (asserts! (> price-per-unit u0) err-invalid-amount)
    (asserts! (> departure-height block-height) err-invalid-amount)
    (asserts! (> estimated-arrival departure-height) err-invalid-amount)
    
    (initialize-operator operator)
    
    (map-set capacity-listings
      { listing-id: listing-id }
      {
        operator: operator,
        vessel-id: vessel-id,
        route: route,
        available-capacity: total-capacity,
        total-capacity: total-capacity,
        price-per-unit: price-per-unit,
        departure-height: departure-height,
        estimated-arrival: estimated-arrival,
        status: "active",
        created-at: block-height
      }
    )
    
    ;; Update operator profile
    (match (map-get? operators { operator: operator })
      profile
        (map-set operators
          { operator: operator }
          (merge profile { total-listings: (+ (get total-listings profile) u1) })
        )
      false
    )
    
    (var-set capacity-nonce listing-id)
    (ok listing-id)
  )
)

;; Update capacity availability
(define-public (update-capacity (listing-id uint) (new-available-capacity uint))
  (let
    (
      (listing (unwrap! (map-get? capacity-listings { listing-id: listing-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get operator listing)) err-unauthorized)
    (asserts! (is-eq (get status listing) "active") err-invalid-status)
    (asserts! (<= new-available-capacity (get total-capacity listing)) err-invalid-amount)
    
    (map-set capacity-listings
      { listing-id: listing-id }
      (merge listing { available-capacity: new-available-capacity })
    )
    (ok true)
  )
)

;; Cancel capacity listing
(define-public (cancel-listing (listing-id uint))
  (let
    (
      (listing (unwrap! (map-get? capacity-listings { listing-id: listing-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get operator listing)) err-unauthorized)
    (asserts! (is-eq (get status listing) "active") err-invalid-status)
    
    (map-set capacity-listings
      { listing-id: listing-id }
      (merge listing { status: "cancelled" })
    )
    (ok true)
  )
)

;; Book capacity
(define-public (book-capacity (listing-id uint) (capacity-requested uint))
  (let
    (
      (listing (unwrap! (map-get? capacity-listings { listing-id: listing-id }) err-not-found))
      (booking-id (+ (var-get booking-nonce) u1))
      (shipper tx-sender)
      (total-price (calculate-total-price (get price-per-unit listing) capacity-requested))
      (platform-fee (calculate-platform-fee total-price))
      (escrow-amount (+ total-price platform-fee))
    )
    (asserts! (is-eq (get status listing) "active") err-invalid-status)
    (asserts! (> capacity-requested u0) err-invalid-amount)
    (asserts! (<= capacity-requested (get available-capacity listing)) err-insufficient-capacity)
    (asserts! (not (is-eq shipper (get operator listing))) err-unauthorized)
    (asserts! (> (get departure-height listing) block-height) err-not-departed)
    
    (initialize-shipper shipper)
    
    ;; Transfer to escrow
    (try! (stx-transfer? escrow-amount shipper (as-contract tx-sender)))
    
    ;; Create booking
    (map-set bookings
      { booking-id: booking-id }
      {
        listing-id: listing-id,
        shipper: shipper,
        capacity-booked: capacity-requested,
        total-price: total-price,
        escrow-amount: escrow-amount,
        status: "confirmed",
        booked-at: block-height,
        loaded-at: none,
        delivered-at: none
      }
    )
    
    (map-set escrow-balances
      { booking-id: booking-id }
      { amount: escrow-amount }
    )
    
    ;; Initialize tracking
    (initialize-shipment-tracking booking-id)
    
    ;; Update capacity
    (map-set capacity-listings
      { listing-id: listing-id }
      (merge listing {
        available-capacity: (- (get available-capacity listing) capacity-requested),
        status: (if (is-eq (- (get available-capacity listing) capacity-requested) u0) "full" "active")
      })
    )
    
    ;; Update profiles
    (match (map-get? operators { operator: (get operator listing) })
      op-profile
        (map-set operators
          { operator: (get operator listing) }
          (merge op-profile { total-bookings-received: (+ (get total-bookings-received op-profile) u1) })
        )
      false
    )
    
    (match (map-get? shippers { shipper: shipper })
      sh-profile
        (map-set shippers
          { shipper: shipper }
          (merge sh-profile { total-bookings: (+ (get total-bookings sh-profile) u1) })
        )
      false
    )
    
    (var-set booking-nonce booking-id)
    (ok booking-id)
  )
)

;; Confirm loading
(define-public (confirm-loading (booking-id uint))
  (let
    (
      (booking (unwrap! (map-get? bookings { booking-id: booking-id }) err-not-found))
      (listing (unwrap! (map-get? capacity-listings { listing-id: (get listing-id booking) }) err-not-found))
      (tracking (unwrap! (map-get? shipment-tracking { booking-id: booking-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get operator listing)) err-unauthorized)
    (asserts! (is-eq (get status booking) "confirmed") err-invalid-status)
    (asserts! (not (get loading-confirmed tracking)) err-already-booked)
    
    (map-set shipment-tracking
      { booking-id: booking-id }
      (merge tracking {
        loading-confirmed: true,
        last-update: block-height
      })
    )
    
    (map-set bookings
      { booking-id: booking-id }
      (merge booking {
        status: "loaded",
        loaded-at: (some block-height)
      })
    )
    (ok true)
  )
)

;; Confirm departure
(define-public (confirm-departure (booking-id uint))
  (let
    (
      (booking (unwrap! (map-get? bookings { booking-id: booking-id }) err-not-found))
      (listing (unwrap! (map-get? capacity-listings { listing-id: (get listing-id booking) }) err-not-found))
      (tracking (unwrap! (map-get? shipment-tracking { booking-id: booking-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get operator listing)) err-unauthorized)
    (asserts! (is-eq (get status booking) "loaded") err-invalid-status)
    (asserts! (get loading-confirmed tracking) err-invalid-status)
    
    (map-set shipment-tracking
      { booking-id: booking-id }
      (merge tracking {
        departure-confirmed: true,
        in-transit: true,
        last-update: block-height
      })
    )
    
    (map-set bookings
      { booking-id: booking-id }
      (merge booking { status: "in-transit" })
    )
    (ok true)
  )
)

;; Confirm delivery
(define-public (confirm-delivery (booking-id uint))
  (let
    (
      (booking (unwrap! (map-get? bookings { booking-id: booking-id }) err-not-found))
      (listing (unwrap! (map-get? capacity-listings { listing-id: (get listing-id booking) }) err-not-found))
      (tracking (unwrap! (map-get? shipment-tracking { booking-id: booking-id }) err-not-found))
      (escrow (unwrap! (map-get? escrow-balances { booking-id: booking-id }) err-not-found))
      (operator (get operator listing))
      (shipper (get shipper booking))
      (total-price (get total-price booking))
      (platform-fee (calculate-platform-fee total-price))
    )
    (asserts! (is-eq tx-sender shipper) err-unauthorized)
    (asserts! (is-eq (get status booking) "in-transit") err-invalid-status)
    (asserts! (get in-transit tracking) err-not-departed)
    (asserts! (not (get delivery-confirmed tracking)) err-already-delivered)
    
    ;; Release payment to operator
    (try! (as-contract (stx-transfer? total-price tx-sender operator)))
    
    ;; Transfer platform fee
    (try! (as-contract (stx-transfer? platform-fee tx-sender contract-owner)))
    
    ;; Update tracking
    (map-set shipment-tracking
      { booking-id: booking-id }
      (merge tracking {
        in-transit: false,
        arrival-confirmed: true,
        delivery-confirmed: true,
        last-update: block-height
      })
    )
    
    ;; Update booking
    (map-set bookings
      { booking-id: booking-id }
      (merge booking {
        status: "delivered",
        delivered-at: (some block-height)
      })
    )
    
    ;; Clear escrow
    (map-delete escrow-balances { booking-id: booking-id })
    
    ;; Update profiles
    (match (map-get? operators { operator: operator })
      op-profile
        (map-set operators
          { operator: operator }
          (merge op-profile {
            total-capacity-shared: (+ (get total-capacity-shared op-profile) (get capacity-booked booking))
          })
        )
      false
    )
    
    (match (map-get? shippers { shipper: shipper })
      sh-profile
        (map-set shippers
          { shipper: shipper }
          (merge sh-profile {
            total-capacity-used: (+ (get total-capacity-used sh-profile) (get capacity-booked booking))
          })
        )
      false
    )
    
    (ok true)
  )
)

;; Create dispute
(define-public (create-dispute (booking-id uint) (reason (string-ascii 500)))
  (let
    (
      (booking (unwrap! (map-get? bookings { booking-id: booking-id }) err-not-found))
      (listing (unwrap! (map-get? capacity-listings { listing-id: (get listing-id booking) }) err-not-found))
      (dispute-id (+ (var-get dispute-nonce) u1))
      (initiator tx-sender)
    )
    (asserts!
      (or (is-eq initiator (get shipper booking)) (is-eq initiator (get operator listing)))
      err-unauthorized
    )
    (asserts! (not (is-eq (get status booking) "delivered")) err-already-delivered)
    
    (map-set disputes
      { dispute-id: dispute-id }
      {
        booking-id: booking-id,
        initiator: initiator,
        reason: reason,
        status: "open",
        created-at: block-height,
        resolved-at: none
      }
    )
    
    (map-set bookings
      { booking-id: booking-id }
      (merge booking { status: "disputed" })
    )
    
    (var-set dispute-nonce dispute-id)
    (ok dispute-id)
  )
)

;; Resolve dispute
(define-public (resolve-dispute (dispute-id uint) (refund-to-shipper bool))
  (let
    (
      (dispute (unwrap! (map-get? disputes { dispute-id: dispute-id }) err-not-found))
      (booking (unwrap! (map-get? bookings { booking-id: (get booking-id dispute) }) err-not-found))
      (listing (unwrap! (map-get? capacity-listings { listing-id: (get listing-id booking) }) err-not-found))
      (escrow (unwrap! (map-get? escrow-balances { booking-id: (get booking-id dispute) }) err-not-found))
      (operator (get operator listing))
      (shipper (get shipper booking))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-eq (get status dispute) "open") err-invalid-status)
    
    ;; Refund or release funds
    (if refund-to-shipper
      (try! (as-contract (stx-transfer? (get amount escrow) tx-sender shipper)))
      (try! (as-contract (stx-transfer? (get amount escrow) tx-sender operator)))
    )
    
    (map-set disputes
      { dispute-id: dispute-id }
      (merge dispute {
        status: "resolved",
        resolved-at: (some block-height)
      })
    )
    
    (map-set bookings
      { booking-id: (get booking-id dispute) }
      (merge booking {
        status: (if refund-to-shipper "refunded" "completed")
      })
    )
    
    (map-delete escrow-balances { booking-id: (get booking-id dispute) })
    (ok true)
  )
)

;; Rate counterparty
(define-public (rate-counterparty (booking-id uint) (rating uint))
  (let
    (
      (booking (unwrap! (map-get? bookings { booking-id: booking-id }) err-not-found))
      (listing (unwrap! (map-get? capacity-listings { listing-id: (get listing-id booking) }) err-not-found))
      (operator (get operator listing))
      (shipper (get shipper booking))
      (rated-user (if (is-eq tx-sender shipper) operator shipper))
    )
    (asserts! (or (is-eq tx-sender shipper) (is-eq tx-sender operator)) err-unauthorized)
    (asserts! (is-eq (get status booking) "delivered") err-invalid-status)
    (asserts! (and (>= rating u1) (<= rating u5)) err-invalid-amount)
    
    (if (is-eq rated-user operator)
      (match (map-get? operators { operator: rated-user })
        profile
          (begin
            (map-set operators
              { operator: rated-user }
              (merge profile {
                total-rating: (+ (get total-rating profile) rating),
                rating-count: (+ (get rating-count profile) u1)
              })
            )
            (ok true)
          )
        err-not-found
      )
      (match (map-get? shippers { shipper: rated-user })
        profile
          (begin
            (map-set shippers
              { shipper: rated-user }
              (merge profile {
                total-rating: (+ (get total-rating profile) rating),
                rating-count: (+ (get rating-count profile) u1)
              })
            )
            (ok true)
          )
        err-not-found
      )
    )
  )
)

;; Admin functions
(define-public (verify-operator (operator principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (initialize-operator operator)
    (match (map-get? operators { operator: operator })
      profile
        (begin
          (map-set operators
            { operator: operator }
            (merge profile { is-verified: true })
          )
          (ok true)
        )
      err-not-found
    )
  )
)

(define-public (set-platform-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-fee u10) err-invalid-amount)
    (var-set platform-fee-percentage new-fee)
    (ok true)
  )
)


;; title: vessel-capacity-optimizer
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

