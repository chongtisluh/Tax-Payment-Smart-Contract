(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_INVALID_AMOUNT (err u101))
(define-constant ERR_ALREADY_PAID (err u102))
(define-constant ERR_NOT_FOUND (err u103))
(define-constant ERR_INVALID_TAX_RATE (err u104))
(define-constant ERR_PAYMENT_EXPIRED (err u105))
(define-constant ERR_INSUFFICIENT_BALANCE (err u106))
(define-constant ERR_INVALID_REFUND (err u107))

;; ===========================================
;; AUDIT TRAIL SYSTEM - New Feature
;; ===========================================

;; Additional error constants for audit trail
(define-constant ERR_AUDIT_LOG_FULL (err u200))
(define-constant ERR_AUDIT_UNAUTHORIZED_ACCESS (err u201))
(define-constant ERR_AUDIT_INVALID_EVENT_TYPE (err u202))

;; Data variables
(define-data-var contract-owner principal CONTRACT_OWNER)
(define-data-var default-tax-rate uint u15)
(define-data-var payment-deadline uint u52560)
(define-data-var total-collected uint u0)
(define-data-var penalty-rate uint u5)

;; Audit system variables
(define-data-var audit-counter uint u0)
(define-data-var audit-enabled bool true)
(define-data-var max-audit-entries uint u10000)

(define-map taxpayers
    principal
    {
        tax-owed: uint,
        amount-paid: uint,
        last-payment-block: uint,
        tax-rate: uint,
        is-registered: bool,
        penalty-applied: bool,
    }
)

(define-map tax-payments
    uint
    {
        taxpayer: principal,
        amount: uint,
        block-height: uint,
        tax-type: (string-ascii 50),
        is-penalty: bool,
    }
)

(define-map tax-refunds
    uint
    {
        taxpayer: principal,
        amount: uint,
        block-height: uint,
        reason: (string-ascii 100),
    }
)

(define-map tax-rates
    (string-ascii 50)
    uint
)

;; Comprehensive audit trail map - NEW FEATURE
(define-map audit-trail
    uint
    {
        event-type: (string-ascii 50),
        actor: principal,
        target-entity: (optional principal),
        block-height: uint,
        timestamp: uint,
        action-data: {
            amount: (optional uint),
            previous-value: (optional uint),
            new-value: (optional uint),
            description: (string-ascii 100),
        },
        transaction-hash: (buff 32),
        is-critical: bool,
    }
)

;; Event categories for audit classification - NEW FEATURE
(define-map event-categories
    (string-ascii 50)
    {
        is-critical: bool,
        requires-approval: bool,
        retention-blocks: uint,
    }
)

(define-data-var payment-counter uint u0)
(define-data-var refund-counter uint u0)

;; ===========================================
;; READ-ONLY FUNCTIONS
;; ===========================================

(define-read-only (get-contract-owner)
    (var-get contract-owner)
)

(define-read-only (get-default-tax-rate)
    (var-get default-tax-rate)
)

(define-read-only (get-payment-deadline)
    (var-get payment-deadline)
)

(define-read-only (get-total-collected)
    (var-get total-collected)
)

(define-read-only (get-penalty-rate)
    (var-get penalty-rate)
)

(define-read-only (get-taxpayer-info (taxpayer principal))
    (map-get? taxpayers taxpayer)
)

(define-read-only (get-payment-info (payment-id uint))
    (map-get? tax-payments payment-id)
)

(define-read-only (get-refund-info (refund-id uint))
    (map-get? tax-refunds refund-id)
)

(define-read-only (get-refund-counter)
    (var-get refund-counter)
)

(define-read-only (get-tax-rate-by-type (tax-type (string-ascii 50)))
    (default-to (var-get default-tax-rate) (map-get? tax-rates tax-type))
)

;; NEW AUDIT TRAIL READ-ONLY FUNCTIONS
(define-read-only (get-audit-entry (audit-id uint))
    (map-get? audit-trail audit-id)
)

(define-read-only (get-audit-counter)
    (var-get audit-counter)
)

(define-read-only (is-audit-enabled)
    (var-get audit-enabled)
)

(define-read-only (get-event-category (event-type (string-ascii 50)))
    (map-get? event-categories event-type)
)

(define-read-only (calculate-tax-owed
        (taxpayer principal)
        (income uint)
        (tax-type (string-ascii 50))
    )
    (let (
            (rate (get-tax-rate-by-type tax-type))
            (tax-amount (/ (* income rate) u100))
        )
        (ok tax-amount)
    )
)

(define-read-only (calculate-penalty (taxpayer principal))
    (match (map-get? taxpayers taxpayer)
        taxpayer-data (let (
                (current-block stacks-block-height)
                (last-payment (get last-payment-block taxpayer-data))
                (blocks-overdue (- current-block last-payment))
                (base-penalty (/ (* (get tax-owed taxpayer-data) (var-get penalty-rate)) u100))
            )
            (if (> blocks-overdue (var-get payment-deadline))
                (ok base-penalty)
                (ok u0)
            )
        )
        (ok u0)
    )
)

(define-read-only (is-payment-overdue (taxpayer principal))
    (match (map-get? taxpayers taxpayer)
        taxpayer-data (let (
                (current-block stacks-block-height)
                (last-payment (get last-payment-block taxpayer-data))
                (deadline (var-get payment-deadline))
            )
            (> (- current-block last-payment) deadline)
        )
        false
    )
)

(define-read-only (get-contract-balance)
    (stx-get-balance (as-contract tx-sender))
)

(define-read-only (get-taxpayer-balance (taxpayer principal))
    (match (map-get? taxpayers taxpayer)
        taxpayer-data (- (get tax-owed taxpayer-data) (get amount-paid taxpayer-data))
        u0
    )
)

(define-read-only (get-payment-status (taxpayer principal))
    (match (map-get? taxpayers taxpayer)
        taxpayer-data (let (
                (total-owed (get tax-owed taxpayer-data))
                (total-paid (get amount-paid taxpayer-data))
            )
            {
                fully-paid: (>= total-paid total-owed),
                remaining-balance: (if (>= total-paid total-owed)
                    u0
                    (- total-owed total-paid)
                ),
                overdue: (is-payment-overdue taxpayer),
                penalty-applied: (get penalty-applied taxpayer-data),
            }
        )
        {
            fully-paid: false,
            remaining-balance: u0,
            overdue: false,
            penalty-applied: false,
        }
    )
)

;; ===========================================
;; AUDIT TRAIL FUNCTIONS - NEW FEATURE
;; ===========================================

(define-public (log-audit-event
        (event-type (string-ascii 50))
        (target-entity (optional principal))
        (amount (optional uint))
        (previous-value (optional uint))
        (new-value (optional uint))
        (description (string-ascii 100))
    )
    (let (
            (audit-id (+ (var-get audit-counter) u1))
            (current-block stacks-block-height)
            (tx-hash (default-to
                0x00000000000000000000000000000000000000000000000000000000000000
                (get-stacks-block-info? id-header-hash current-block)
            ))
        )
        (asserts! (var-get audit-enabled) (ok audit-id))
        (asserts! (<= audit-id (var-get max-audit-entries)) ERR_AUDIT_LOG_FULL)

        (map-set audit-trail audit-id {
            event-type: event-type,
            actor: tx-sender,
            target-entity: target-entity,
            block-height: current-block,
            timestamp: (default-to u0 (get-stacks-block-info? time current-block)),
            action-data: {
                amount: amount,
                previous-value: previous-value,
                new-value: new-value,
                description: description,
            },
            transaction-hash: tx-hash,
            is-critical: false,
        })
        (var-set audit-counter audit-id)
        (ok audit-id)
    )
)

(define-public (configure-event-category
        (event-type (string-ascii 50))
        (is-critical bool)
        (requires-approval bool)
        (retention-blocks uint)
    )
    (begin
        (asserts! (is-eq tx-sender (var-get contract-owner)) ERR_UNAUTHORIZED)
        (map-set event-categories event-type {
            is-critical: is-critical,
            requires-approval: requires-approval,
            retention-blocks: retention-blocks,
        })
        (try! (log-audit-event "EVENT_CATEGORY_CONFIGURED" none none none none
            event-type
        ))
        (ok true)
    )
)

(define-public (toggle-audit-system (enabled bool))
    (begin
        (asserts! (is-eq tx-sender (var-get contract-owner)) ERR_UNAUTHORIZED)
        (let ((old-status (var-get audit-enabled)))
            (var-set audit-enabled enabled)
            (try! (log-audit-event "AUDIT_SYSTEM_TOGGLED" none none
                (some (if old-status
                    u1
                    u0
                ))
                (some (if enabled
                    u1
                    u0
                ))
                (if enabled
                    "Audit system enabled"
                    "Audit system disabled"
                )))
            (ok enabled)
        )
    )
)

;; ===========================================
;; ENHANCED PUBLIC FUNCTIONS WITH AUDIT TRAILS
;; ===========================================

(define-public (register-taxpayer
        (taxpayer principal)
        (initial-tax-owed uint)
        (tax-type (string-ascii 50))
    )
    (begin
        (asserts! (is-eq tx-sender (var-get contract-owner)) ERR_UNAUTHORIZED)
        (asserts! (> initial-tax-owed u0) ERR_INVALID_AMOUNT)
        (map-set taxpayers taxpayer {
            tax-owed: initial-tax-owed,
            amount-paid: u0,
            last-payment-block: stacks-block-height,
            tax-rate: (get-tax-rate-by-type tax-type),
            is-registered: true,
            penalty-applied: false,
        })
        (try! (log-audit-event "TAXPAYER_REGISTERED" (some taxpayer)
            (some initial-tax-owed) none none
            "New taxpayer registered with initial tax liability"
        ))
        (ok true)
    )
)

(define-public (set-tax-rate
        (tax-type (string-ascii 50))
        (rate uint)
    )
    (begin
        (asserts! (is-eq tx-sender (var-get contract-owner)) ERR_UNAUTHORIZED)
        (asserts! (<= rate u100) ERR_INVALID_TAX_RATE)
        (let ((old-rate (default-to u0 (map-get? tax-rates tax-type))))
            (map-set tax-rates tax-type rate)
            (try! (log-audit-event "TAX_RATE_UPDATED" none none (some old-rate)
                (some rate) tax-type
            ))
            (ok true)
        )
    )
)

(define-public (update-default-tax-rate (new-rate uint))
    (begin
        (asserts! (is-eq tx-sender (var-get contract-owner)) ERR_UNAUTHORIZED)
        (asserts! (<= new-rate u100) ERR_INVALID_TAX_RATE)
        (let ((old-rate (var-get default-tax-rate)))
            (var-set default-tax-rate new-rate)
            (try! (log-audit-event "SYSTEM_CONFIG_CHANGED" none none (some old-rate)
                (some new-rate) "Default tax rate updated"
            ))
            (ok true)
        )
    )
)

(define-public (update-payment-deadline (new-deadline uint))
    (begin
        (asserts! (is-eq tx-sender (var-get contract-owner)) ERR_UNAUTHORIZED)
        (let ((old-deadline (var-get payment-deadline)))
            (var-set payment-deadline new-deadline)
            (try! (log-audit-event "SYSTEM_CONFIG_CHANGED" none none
                (some old-deadline) (some new-deadline)
                "Payment deadline updated"
            ))
            (ok true)
        )
    )
)

(define-public (update-penalty-rate (new-rate uint))
    (begin
        (asserts! (is-eq tx-sender (var-get contract-owner)) ERR_UNAUTHORIZED)
        (asserts! (<= new-rate u50) ERR_INVALID_TAX_RATE)
        (let ((old-rate (var-get penalty-rate)))
            (var-set penalty-rate new-rate)
            (try! (log-audit-event "SYSTEM_CONFIG_CHANGED" none none (some old-rate)
                (some new-rate) "Penalty rate updated"
            ))
            (ok true)
        )
    )
)

(define-public (pay-tax
        (amount uint)
        (tax-type (string-ascii 50))
    )
    (let (
            (current-block stacks-block-height)
            (payment-id (+ (var-get payment-counter) u1))
        )
        (asserts! (> amount u0) ERR_INVALID_AMOUNT)
        (match (map-get? taxpayers tx-sender)
            taxpayer-data (let (
                    (remaining-tax (- (get tax-owed taxpayer-data)
                        (get amount-paid taxpayer-data)
                    ))
                    (new-amount-paid (+ (get amount-paid taxpayer-data) amount))
                )
                (asserts! (get is-registered taxpayer-data) ERR_NOT_FOUND)
                (asserts! (<= amount remaining-tax) ERR_INVALID_AMOUNT)
                (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
                (map-set taxpayers tx-sender
                    (merge taxpayer-data {
                        amount-paid: new-amount-paid,
                        last-payment-block: current-block,
                    })
                )
                (map-set tax-payments payment-id {
                    taxpayer: tx-sender,
                    amount: amount,
                    block-height: current-block,
                    tax-type: tax-type,
                    is-penalty: false,
                })
                (var-set payment-counter payment-id)
                (var-set total-collected (+ (var-get total-collected) amount))
                (try! (log-audit-event "TAX_PAYMENT_MADE" (some tx-sender)
                    (some amount) (some (get amount-paid taxpayer-data))
                    (some new-amount-paid)
                    "Tax payment processed successfully"
                ))
                (ok payment-id)
            )
            ERR_NOT_FOUND
        )
    )
)

(define-public (pay-penalty)
    (let (
            (current-block stacks-block-height)
            (payment-id (+ (var-get payment-counter) u1))
        )
        (match (map-get? taxpayers tx-sender)
            taxpayer-data (let ((penalty-amount (unwrap! (calculate-penalty tx-sender) ERR_INVALID_AMOUNT)))
                (asserts! (get is-registered taxpayer-data) ERR_NOT_FOUND)
                (asserts! (> penalty-amount u0) ERR_INVALID_AMOUNT)
                (asserts! (not (get penalty-applied taxpayer-data))
                    ERR_ALREADY_PAID
                )
                (try! (stx-transfer? penalty-amount tx-sender (as-contract tx-sender)))
                (map-set taxpayers tx-sender
                    (merge taxpayer-data {
                        penalty-applied: true,
                        last-payment-block: current-block,
                    })
                )
                (map-set tax-payments payment-id {
                    taxpayer: tx-sender,
                    amount: penalty-amount,
                    block-height: current-block,
                    tax-type: "penalty",
                    is-penalty: true,
                })
                (var-set payment-counter payment-id)
                (var-set total-collected
                    (+ (var-get total-collected) penalty-amount)
                )
                (try! (log-audit-event "PENALTY_APPLIED" (some tx-sender)
                    (some penalty-amount) none none
                    "Penalty payment processed"
                ))
                (ok payment-id)
            )
            ERR_NOT_FOUND
        )
    )
)

(define-public (apply-penalty-to-taxpayer (taxpayer principal))
    (begin
        (asserts! (is-eq tx-sender (var-get contract-owner)) ERR_UNAUTHORIZED)
        (match (map-get? taxpayers taxpayer)
            taxpayer-data (let (
                    (penalty-amount (unwrap! (calculate-penalty taxpayer) ERR_INVALID_AMOUNT))
                    (updated-tax-owed (+ (get tax-owed taxpayer-data) penalty-amount))
                )
                (asserts! (get is-registered taxpayer-data) ERR_NOT_FOUND)
                (asserts! (> penalty-amount u0) ERR_INVALID_AMOUNT)
                (map-set taxpayers taxpayer
                    (merge taxpayer-data {
                        tax-owed: updated-tax-owed,
                        penalty-applied: true,
                    })
                )
                (try! (log-audit-event "PENALTY_APPLIED" (some taxpayer)
                    (some penalty-amount)
                    (some (get tax-owed taxpayer-data))
                    (some updated-tax-owed)
                    "Administrative penalty applied to taxpayer"
                ))
                (ok penalty-amount)
            )
            ERR_NOT_FOUND
        )
    )
)

(define-public (withdraw-funds
        (amount uint)
        (recipient principal)
    )
    (begin
        (asserts! (is-eq tx-sender (var-get contract-owner)) ERR_UNAUTHORIZED)
        (asserts! (> amount u0) ERR_INVALID_AMOUNT)
        (asserts! (<= amount (stx-get-balance (as-contract tx-sender)))
            ERR_INSUFFICIENT_BALANCE
        )
        (try! (log-audit-event "FUNDS_WITHDRAWN" (some recipient) (some amount) none
            none "Contract funds withdrawn by owner"
        ))
        (as-contract (stx-transfer? amount tx-sender recipient))
    )
)

(define-public (process-refund
        (taxpayer principal)
        (amount uint)
        (reason (string-ascii 100))
    )
    (let (
            (current-block stacks-block-height)
            (refund-id (+ (var-get refund-counter) u1))
        )
        (asserts! (is-eq tx-sender (var-get contract-owner)) ERR_UNAUTHORIZED)
        (asserts! (> amount u0) ERR_INVALID_AMOUNT)
        (asserts! (<= amount (stx-get-balance (as-contract tx-sender)))
            ERR_INSUFFICIENT_BALANCE
        )
        (match (map-get? taxpayers taxpayer)
            taxpayer-data (begin
                (asserts! (get is-registered taxpayer-data) ERR_NOT_FOUND)
                (let ((paid (get amount-paid taxpayer-data)))
                    (asserts! (>= paid amount) ERR_INVALID_REFUND)
                    (map-set taxpayers taxpayer
                        (merge taxpayer-data { amount-paid: (- paid amount) })
                    )
                    (var-set total-collected (- (var-get total-collected) amount))
                    (map-set tax-refunds refund-id {
                        taxpayer: taxpayer,
                        amount: amount,
                        block-height: current-block,
                        reason: reason,
                    })
                    (var-set refund-counter refund-id)
                    (try! (log-audit-event "TAX_REFUND_ISSUED" (some taxpayer)
                        (some amount) (some paid) (some (- paid amount))
                        reason
                    ))
                    (as-contract (stx-transfer? amount tx-sender taxpayer))
                )
            )
            ERR_NOT_FOUND
        )
    )
)

(define-public (update-taxpayer-tax-owed
        (taxpayer principal)
        (new-amount uint)
    )
    (begin
        (asserts! (is-eq tx-sender (var-get contract-owner)) ERR_UNAUTHORIZED)
        (match (map-get? taxpayers taxpayer)
            taxpayer-data (begin
                (asserts! (get is-registered taxpayer-data) ERR_NOT_FOUND)
                (let ((old-amount (get tax-owed taxpayer-data)))
                    (map-set taxpayers taxpayer
                        (merge taxpayer-data { tax-owed: new-amount })
                    )
                    (try! (log-audit-event "TAX_LIABILITY_ADJUSTED" (some taxpayer)
                        none (some old-amount) (some new-amount)
                        "Tax liability manually adjusted by administrator"
                    ))
                    (ok true)
                )
            )
            ERR_NOT_FOUND
        )
    )
)

(define-public (transfer-ownership (new-owner principal))
    (begin
        (asserts! (is-eq tx-sender (var-get contract-owner)) ERR_UNAUTHORIZED)
        (let ((old-owner (var-get contract-owner)))
            (var-set contract-owner new-owner)
            (try! (log-audit-event "OWNERSHIP_TRANSFERRED" (some new-owner) none none
                none "Contract ownership transferred"
            ))
            (ok true)
        )
    )
)

;; Initialize default event categories
(map-set event-categories "TAXPAYER_REGISTERED" {
    is-critical: true,
    requires-approval: false,
    retention-blocks: u262800,
})
(map-set event-categories "TAX_PAYMENT_MADE" {
    is-critical: true,
    requires-approval: false,
    retention-blocks: u262800,
})
(map-set event-categories "PENALTY_APPLIED" {
    is-critical: true,
    requires-approval: false,
    retention-blocks: u525600,
})
(map-set event-categories "FUNDS_WITHDRAWN" {
    is-critical: true,
    requires-approval: true,
    retention-blocks: u525600,
})
(map-set event-categories "OWNERSHIP_TRANSFERRED" {
    is-critical: true,
    requires-approval: true,
    retention-blocks: u1051200,
})
(map-set event-categories "TAX_RATE_UPDATED" {
    is-critical: false,
    requires-approval: false,
    retention-blocks: u262800,
})
(map-set event-categories "SYSTEM_CONFIG_CHANGED" {
    is-critical: false,
    requires-approval: false,
    retention-blocks: u131400,
})
(map-set event-categories "TAX_LIABILITY_ADJUSTED" {
    is-critical: true,
    requires-approval: false,
    retention-blocks: u525600,
})
(map-set event-categories "TAX_REFUND_ISSUED" {
    is-critical: true,
    requires-approval: true,
    retention-blocks: u262800,
})
