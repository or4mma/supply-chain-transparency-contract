;; Quality Assurance Verification Smart Contract
;; This contract provides quality assurance and certification verification
;; functionality for supply chain transparency

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_OWNER_ONLY (err u100))
(define-constant ERR_INVALID_INPUT (err u101))
(define-constant ERR_NOT_FOUND (err u102))
(define-constant ERR_ALREADY_EXISTS (err u103))
(define-constant ERR_INSUFFICIENT_BALANCE (err u104))
(define-constant ERR_UNAUTHORIZED (err u105))
(define-constant ERR_INVALID_CERTIFICATION (err u106))
(define-constant ERR_EXPIRED_CERTIFICATION (err u107))

;; Data Variables
(define-data-var contract-admin principal tx-sender)
(define-data-var is-active bool true)
(define-data-var total-certifications uint u0)
(define-data-var total-inspections uint u0)

;; Data Maps
(define-map certifications uint 
    {
        id: uint,
        product-id: uint,
        certification-type: (string-ascii 50),
        issuer: principal,
        issued-at: uint,
        expires-at: uint,
        status: (string-ascii 20),
        metadata: (string-ascii 200),
        verified: bool
    })

(define-map quality-inspections uint
    {
        id: uint,
        product-id: uint,
        inspector: principal,
        inspection-date: uint,
        quality-score: uint,
        passed: bool,
        notes: (string-ascii 300),
        verified: bool
    })

(define-map authorized-inspectors principal bool)
(define-map certification-issuers principal bool)
(define-map product-certifications uint (list 10 uint))
(define-map product-quality-history uint (list 15 uint))

;; Public Functions

;; Authorize quality inspector
(define-public (authorize-inspector (inspector principal))
    (begin
        (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_OWNER_ONLY)
        (asserts! (var-get is-active) ERR_UNAUTHORIZED)
        (map-set authorized-inspectors inspector true)
        (print {event: "inspector-authorized", inspector: inspector})
        (ok true)
    )
)

;; Authorize certification issuer
(define-public (authorize-issuer (issuer principal))
    (begin
        (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_OWNER_ONLY)
        (asserts! (var-get is-active) ERR_UNAUTHORIZED)
        (map-set certification-issuers issuer true)
        (print {event: "issuer-authorized", issuer: issuer})
        (ok true)
    )
)

;; Issue quality certification
(define-public (issue-certification (product-id uint) (cert-type (string-ascii 50)) (expires-at uint) (metadata (string-ascii 200)))
    (let ((cert-id (+ (var-get total-certifications) u1)))
        (begin
            (asserts! (var-get is-active) ERR_UNAUTHORIZED)
            (asserts! (default-to false (map-get? certification-issuers tx-sender)) ERR_UNAUTHORIZED)
            (asserts! (> (len cert-type) u0) ERR_INVALID_INPUT)
            (asserts! (> expires-at block-height) ERR_INVALID_INPUT)
            (map-set certifications cert-id {
                id: cert-id,
                product-id: product-id,
                certification-type: cert-type,
                issuer: tx-sender,
                issued-at: block-height,
                expires-at: expires-at,
                status: "active",
                metadata: metadata,
                verified: false
            })
            (let ((current-certs (default-to (list) (map-get? product-certifications product-id))))
                (map-set product-certifications product-id 
                    (unwrap! (as-max-len? (append current-certs cert-id) u10) ERR_INVALID_INPUT))
            )
            (var-set total-certifications cert-id)
            (print {event: "certification-issued", id: cert-id, product-id: product-id, type: cert-type})
            (ok cert-id)
        )
    )
)

;; Conduct quality inspection
(define-public (conduct-inspection (product-id uint) (quality-score uint) (passed bool) (notes (string-ascii 300)))
    (let ((inspection-id (+ (var-get total-inspections) u1)))
        (begin
            (asserts! (var-get is-active) ERR_UNAUTHORIZED)
            (asserts! (default-to false (map-get? authorized-inspectors tx-sender)) ERR_UNAUTHORIZED)
            (asserts! (<= quality-score u100) ERR_INVALID_INPUT)
            (map-set quality-inspections inspection-id {
                id: inspection-id,
                product-id: product-id,
                inspector: tx-sender,
                inspection-date: block-height,
                quality-score: quality-score,
                passed: passed,
                notes: notes,
                verified: false
            })
            (let ((current-history (default-to (list) (map-get? product-quality-history product-id))))
                (map-set product-quality-history product-id 
                    (unwrap! (as-max-len? (append current-history inspection-id) u15) ERR_INVALID_INPUT))
            )
            (var-set total-inspections inspection-id)
            (print {event: "inspection-conducted", id: inspection-id, product-id: product-id, score: quality-score, passed: passed})
            (ok inspection-id)
        )
    )
)

;; Verify certification
(define-public (verify-certification (cert-id uint))
    (let ((cert (unwrap! (map-get? certifications cert-id) ERR_NOT_FOUND)))
        (begin
            (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_OWNER_ONLY)
            (asserts! (var-get is-active) ERR_UNAUTHORIZED)
            (asserts! (> (get expires-at cert) block-height) ERR_EXPIRED_CERTIFICATION)
            (map-set certifications cert-id (merge cert {verified: true}))
            (print {event: "certification-verified", cert-id: cert-id})
            (ok true)
        )
    )
)

;; Verify quality inspection
(define-public (verify-inspection (inspection-id uint))
    (let ((inspection (unwrap! (map-get? quality-inspections inspection-id) ERR_NOT_FOUND)))
        (begin
            (asserts! (is-eq tx-sender (var-get contract-admin)) ERR_OWNER_ONLY)
            (asserts! (var-get is-active) ERR_UNAUTHORIZED)
            (map-set quality-inspections inspection-id (merge inspection {verified: true}))
            (print {event: "inspection-verified", inspection-id: inspection-id})
            (ok true)
        )
    )
)

;; Revoke certification
(define-public (revoke-certification (cert-id uint))
    (let ((cert (unwrap! (map-get? certifications cert-id) ERR_NOT_FOUND)))
        (begin
            (asserts! (var-get is-active) ERR_UNAUTHORIZED)
            (asserts! (or (is-eq tx-sender (get issuer cert))
                         (is-eq tx-sender (var-get contract-admin))) ERR_UNAUTHORIZED)
            (map-set certifications cert-id (merge cert {status: "revoked"}))
            (print {event: "certification-revoked", cert-id: cert-id})
            (ok true)
        )
    )
)

;; Update certification status
(define-public (update-certification-status (cert-id uint) (new-status (string-ascii 20)))
    (let ((cert (unwrap! (map-get? certifications cert-id) ERR_NOT_FOUND)))
        (begin
            (asserts! (var-get is-active) ERR_UNAUTHORIZED)
            (asserts! (or (is-eq tx-sender (get issuer cert))
                         (is-eq tx-sender (var-get contract-admin))) ERR_UNAUTHORIZED)
            (asserts! (> (len new-status) u0) ERR_INVALID_INPUT)
            (map-set certifications cert-id (merge cert {status: new-status}))
            (print {event: "certification-status-updated", cert-id: cert-id, status: new-status})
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

;; Get certification information
(define-read-only (get-certification (cert-id uint))
    (map-get? certifications cert-id)
)

;; Get quality inspection
(define-read-only (get-inspection (inspection-id uint))
    (map-get? quality-inspections inspection-id)
)

;; Get product certifications
(define-read-only (get-product-certifications (product-id uint))
    (default-to (list) (map-get? product-certifications product-id))
)

;; Get product quality history
(define-read-only (get-product-quality-history (product-id uint))
    (default-to (list) (map-get? product-quality-history product-id))
)

;; Check if inspector is authorized
(define-read-only (is-authorized-inspector (inspector principal))
    (default-to false (map-get? authorized-inspectors inspector))
)

;; Check if issuer is authorized
(define-read-only (is-authorized-issuer (issuer principal))
    (default-to false (map-get? certification-issuers issuer))
)

;; Check if certification is valid
(define-read-only (is-certification-valid (cert-id uint))
    (match (map-get? certifications cert-id)
        cert (and (is-eq (get status cert) "active")
                  (> (get expires-at cert) block-height)
                  (get verified cert))
        false
    )
)

;; Get contract status
(define-read-only (get-contract-status)
    {
        admin: (var-get contract-admin),
        active: (var-get is-active),
        total-certifications: (var-get total-certifications),
        total-inspections: (var-get total-inspections)
    }
)

;; Get contract statistics
(define-read-only (get-stats)
    {
        total-certifications: (var-get total-certifications),
        total-inspections: (var-get total-inspections),
        contract-admin: (var-get contract-admin),
        is-active: (var-get is-active),
        block-height: block-height
    }
)


;; title: quality-assurance-verification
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

