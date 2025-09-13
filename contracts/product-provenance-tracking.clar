;; Product Provenance Tracking Smart Contract
;; This contract provides core functionality for supply chain transparency
;; and product authenticity verification

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_OWNER_ONLY (err u100))
(define-constant ERR_INVALID_INPUT (err u101))
(define-constant ERR_NOT_FOUND (err u102))
(define-constant ERR_ALREADY_EXISTS (err u103))
(define-constant ERR_INSUFFICIENT_BALANCE (err u104))
(define-constant ERR_UNAUTHORIZED (err u105))
(define-constant ERR_INVALID_STATUS (err u106))
(define-constant ERR_INVALID_OPERATION (err u107))

;; Data Variables
(define-data-var contract-admin principal tx-sender)
(define-data-var is-active bool true)
(define-data-var total-products uint u0)
(define-data-var total-events uint u0)

;; Data Maps
(define-map products uint 
    {
        id: uint,
        name: (string-ascii 100),
        manufacturer: principal,
        origin: (string-ascii 50),
        created-at: uint,
        status: (string-ascii 20),
        current-owner: principal,
        verified: bool
    })

(define-map supply-chain-events uint
    {
        product-id: uint,
        event-type: (string-ascii 30),
        location: (string-ascii 50),
        timestamp: uint,
        actor: principal,
        metadata: (string-ascii 200),
        verified: bool
    })

(define-map authorized-actors principal bool)
(define-map product-ownership uint principal)
(define-map product-history uint (list 20 uint))

;; Public Functions

;; Initialize authorized actor
(define-public (authorize-actor (actor principal))
    (begin
        (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_OWNER_ONLY)
        (asserts! (var-get is-active) ERR_UNAUTHORIZED)
        (map-set authorized-actors actor true)
        (print {event: "actor-authorized", actor: actor})
        (ok true)
    )
)

;; Register new product
(define-public (register-product (name (string-ascii 100)) (origin (string-ascii 50)))
    (let ((product-id (+ (var-get total-products) u1)))
        (begin
            (asserts! (var-get is-active) ERR_UNAUTHORIZED)
            (asserts! (> (len name) u0) ERR_INVALID_INPUT)
            (asserts! (> (len origin) u0) ERR_INVALID_INPUT)
            (map-set products product-id {
                id: product-id,
                name: name,
                manufacturer: tx-sender,
                origin: origin,
                created-at: block-height,
                status: "created",
                current-owner: tx-sender,
                verified: false
            })
            (map-set product-ownership product-id tx-sender)
            (map-set product-history product-id (list product-id))
            (var-set total-products product-id)
            (print {event: "product-registered", id: product-id, name: name, manufacturer: tx-sender})
            (ok product-id)
        )
    )
)

;; Record supply chain event
(define-public (record-event (product-id uint) (event-type (string-ascii 30)) (location (string-ascii 50)) (metadata (string-ascii 200)))
    (let ((event-id (+ (var-get total-events) u1)))
        (begin
            (asserts! (var-get is-active) ERR_UNAUTHORIZED)
            (asserts! (is-some (map-get? products product-id)) ERR_NOT_FOUND)
            (asserts! (> (len event-type) u0) ERR_INVALID_INPUT)
            (asserts! (> (len location) u0) ERR_INVALID_INPUT)
            (map-set supply-chain-events event-id {
                product-id: product-id,
                event-type: event-type,
                location: location,
                timestamp: block-height,
                actor: tx-sender,
                metadata: metadata,
                verified: false
            })
            (var-set total-events event-id)
            (print {event: "supply-chain-event", product-id: product-id, event-type: event-type, actor: tx-sender})
            (ok event-id)
        )
    )
)

;; Transfer product ownership
(define-public (transfer-ownership (product-id uint) (new-owner principal))
    (let ((product (unwrap! (map-get? products product-id) ERR_NOT_FOUND)))
        (begin
            (asserts! (var-get is-active) ERR_UNAUTHORIZED)
            (asserts! (is-eq tx-sender (get current-owner product)) ERR_UNAUTHORIZED)
            (map-set products product-id (merge product {
                current-owner: new-owner,
                status: "transferred"
            }))
            (map-set product-ownership product-id new-owner)
            (print {event: "ownership-transferred", product-id: product-id, from: tx-sender, to: new-owner})
            (ok true)
        )
    )
)

;; Update product status
(define-public (update-product-status (product-id uint) (new-status (string-ascii 20)))
    (let ((product (unwrap! (map-get? products product-id) ERR_NOT_FOUND)))
        (begin
            (asserts! (var-get is-active) ERR_UNAUTHORIZED)
            (asserts! (or (is-eq tx-sender (get current-owner product))
                         (is-eq tx-sender (var-get contract-admin))
                         (default-to false (map-get? authorized-actors tx-sender))) ERR_UNAUTHORIZED)
            (asserts! (> (len new-status) u0) ERR_INVALID_INPUT)
            (map-set products product-id (merge product {status: new-status}))
            (print {event: "status-updated", product-id: product-id, status: new-status})
            (ok true)
        )
    )
)

;; Verify product authenticity
(define-public (verify-product (product-id uint))
    (let ((product (unwrap! (map-get? products product-id) ERR_NOT_FOUND)))
        (begin
            (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_OWNER_ONLY)
            (asserts! (var-get is-active) ERR_UNAUTHORIZED)
            (map-set products product-id (merge product {verified: true}))
            (print {event: "product-verified", product-id: product-id})
            (ok true)
        )
    )
)

;; Verify supply chain event
(define-public (verify-event (event-id uint))
    (let ((event (unwrap! (map-get? supply-chain-events event-id) ERR_NOT_FOUND)))
        (begin
            (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_OWNER_ONLY)
            (asserts! (var-get is-active) ERR_UNAUTHORIZED)
            (map-set supply-chain-events event-id (merge event {verified: true}))
            (print {event: "event-verified", event-id: event-id})
            (ok true)
        )
    )
)

;; Admin functions

;; Toggle contract active status
(define-public (toggle-active)
    (begin
        (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_OWNER_ONLY)
        (var-set is-active (not (var-get is-active)))
        (print {event: "contract-status-changed", active: (var-get is-active)})
        (ok (var-get is-active))
    )
)

;; Transfer admin rights
(define-public (transfer-admin (new-admin principal))
    (begin
        (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_OWNER_ONLY)
        (var-set contract-admin new-admin)
        (print {event: "admin-transferred", old: tx-sender, new: new-admin})
        (ok true)
    )
)

;; Read-only functions

;; Get product information
(define-read-only (get-product (product-id uint))
    (map-get? products product-id)
)

;; Get supply chain event
(define-read-only (get-event (event-id uint))
    (map-get? supply-chain-events event-id)
)

;; Get product owner
(define-read-only (get-product-owner (product-id uint))
    (map-get? product-ownership product-id)
)

;; Get product history
(define-read-only (get-product-history (product-id uint))
    (map-get? product-history product-id)
)

;; Check if actor is authorized
(define-read-only (is-authorized-actor (actor principal))
    (default-to false (map-get? authorized-actors actor))
)

;; Get contract status
(define-read-only (get-contract-status)
    {
        admin: (var-get contract-admin),
        active: (var-get is-active),
        total-products: (var-get total-products),
        total-events: (var-get total-events)
    }
)

;; Get contract statistics
(define-read-only (get-stats)
    {
        total-products: (var-get total-products),
        total-events: (var-get total-events),
        contract-admin: (var-get contract-admin),
        is-active: (var-get is-active),
        block-height: block-height
    }
)


;; title: product-provenance-tracking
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

