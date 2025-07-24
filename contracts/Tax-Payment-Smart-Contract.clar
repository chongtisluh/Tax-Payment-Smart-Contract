(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_INVALID_AMOUNT (err u101))
(define-constant ERR_ALREADY_PAID (err u102))
(define-constant ERR_NOT_FOUND (err u103))
(define-constant ERR_INVALID_TAX_RATE (err u104))
(define-constant ERR_PAYMENT_EXPIRED (err u105))
(define-constant ERR_INSUFFICIENT_BALANCE (err u106))

(define-data-var contract-owner principal CONTRACT_OWNER)
(define-data-var default-tax-rate uint u15)
(define-data-var payment-deadline uint u52560)
(define-data-var total-collected uint u0)
(define-data-var penalty-rate uint u5)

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

(define-map tax-rates
    (string-ascii 50)
    uint
)

(define-data-var payment-counter uint u0)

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

(define-read-only (get-tax-rate-by-type (tax-type (string-ascii 50)))
    (default-to (var-get default-tax-rate) (map-get? tax-rates tax-type))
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
        (map-set tax-rates tax-type rate)
        (ok true)
    )
)

(define-public (update-default-tax-rate (new-rate uint))
    (begin
        (asserts! (is-eq tx-sender (var-get contract-owner)) ERR_UNAUTHORIZED)
        (asserts! (<= new-rate u100) ERR_INVALID_TAX_RATE)
        (var-set default-tax-rate new-rate)
        (ok true)
    )
)

(define-public (update-payment-deadline (new-deadline uint))
    (begin
        (asserts! (is-eq tx-sender (var-get contract-owner)) ERR_UNAUTHORIZED)
        (var-set payment-deadline new-deadline)
        (ok true)
    )
)

(define-public (update-penalty-rate (new-rate uint))
    (begin
        (asserts! (is-eq tx-sender (var-get contract-owner)) ERR_UNAUTHORIZED)
        (asserts! (<= new-rate u50) ERR_INVALID_TAX_RATE)
        (var-set penalty-rate new-rate)
        (ok true)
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
        (as-contract (stx-transfer? amount tx-sender recipient))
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
                (map-set taxpayers taxpayer
                    (merge taxpayer-data { tax-owed: new-amount })
                )
                (ok true)
            )
            ERR_NOT_FOUND
        )
    )
)

(define-public (transfer-ownership (new-owner principal))
    (begin
        (asserts! (is-eq tx-sender (var-get contract-owner)) ERR_UNAUTHORIZED)
        (var-set contract-owner new-owner)
        (ok true)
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
