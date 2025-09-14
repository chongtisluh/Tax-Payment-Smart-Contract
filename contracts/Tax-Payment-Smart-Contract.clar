(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_INVALID_AMOUNT (err u101))
(define-constant ERR_ALREADY_PAID (err u102))
(define-constant ERR_NOT_FOUND (err u103))
(define-constant ERR_INVALID_TAX_RATE (err u104))
(define-constant ERR_PAYMENT_EXPIRED (err u105))
(define-constant ERR_INSUFFICIENT_BALANCE (err u106))
(define-constant ERR_INSTALLMENT_NOT_FOUND (err u107))
(define-constant ERR_INSTALLMENT_ALREADY_PAID (err u108))
(define-constant ERR_INVALID_INSTALLMENT_PLAN (err u109))
(define-constant ERR_NO_REFUND_DUE (err u110))
(define-constant ERR_REFUND_ALREADY_REQUESTED (err u111))
(define-constant ERR_REFUND_NOT_FOUND (err u112))
(define-constant ERR_REFUND_NOT_APPROVED (err u113))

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
(define-data-var installment-counter uint u0)
(define-data-var refund-counter uint u0)

(define-map installment-plans
    uint
    {
        taxpayer: principal,
        total-amount: uint,
        installment-amount: uint,
        installments-paid: uint,
        total-installments: uint,
        next-due-block: uint,
        frequency-blocks: uint,
        is-active: bool,
    }
)

(define-map installment-payments
    {
        plan-id: uint,
        installment-number: uint,
    }
    {
        amount: uint,
        payment-block: uint,
        is-paid: bool,
    }
)

(define-map refund-requests
    uint
    {
        taxpayer: principal,
        refund-amount: uint,
        request-block: uint,
        is-approved: bool,
        is-processed: bool,
        approval-block: uint,
        processed-block: uint,
    }
)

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

(define-read-only (get-installment-plan (plan-id uint))
    (map-get? installment-plans plan-id)
)

(define-read-only (get-installment-payment
        (plan-id uint)
        (installment-number uint)
    )
    (map-get? installment-payments {
        plan-id: plan-id,
        installment-number: installment-number,
    })
)

(define-read-only (get-refund-request (refund-id uint))
    (map-get? refund-requests refund-id)
)

(define-read-only (calculate-refund-amount (taxpayer principal))
    (match (map-get? taxpayers taxpayer)
        taxpayer-data (let (
                (total-owed (get tax-owed taxpayer-data))
                (total-paid (get amount-paid taxpayer-data))
            )
            (if (> total-paid total-owed)
                (ok (- total-paid total-owed))
                (ok u0)
            )
        )
        (ok u0)
    )
)

(define-read-only (is-refund-eligible (taxpayer principal))
    (match (map-get? taxpayers taxpayer)
        taxpayer-data (let (
                (total-owed (get tax-owed taxpayer-data))
                (total-paid (get amount-paid taxpayer-data))
            )
            (> total-paid total-owed)
        )
        false
    )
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

(define-public (create-installment-plan
        (total-amount uint)
        (installment-count uint)
        (frequency-blocks uint)
    )
    (let (
            (plan-id (+ (var-get installment-counter) u1))
            (installment-amount (/ total-amount installment-count))
            (current-block stacks-block-height)
        )
        (asserts! (> total-amount u0) ERR_INVALID_AMOUNT)
        (asserts! (> installment-count u0) ERR_INVALID_INSTALLMENT_PLAN)
        (asserts! (> frequency-blocks u0) ERR_INVALID_INSTALLMENT_PLAN)
        (match (map-get? taxpayers tx-sender)
            taxpayer-data (let ((remaining-balance (- (get tax-owed taxpayer-data) (get amount-paid taxpayer-data))))
                (asserts! (get is-registered taxpayer-data) ERR_NOT_FOUND)
                (asserts! (>= remaining-balance total-amount) ERR_INVALID_AMOUNT)
                (map-set installment-plans plan-id {
                    taxpayer: tx-sender,
                    total-amount: total-amount,
                    installment-amount: installment-amount,
                    installments-paid: u0,
                    total-installments: installment-count,
                    next-due-block: (+ current-block frequency-blocks),
                    frequency-blocks: frequency-blocks,
                    is-active: true,
                })
                (var-set installment-counter plan-id)
                (ok plan-id)
            )
            ERR_NOT_FOUND
        )
    )
)

(define-public (pay-installment (plan-id uint))
    (let (
            (current-block stacks-block-height)
            (payment-id (+ (var-get payment-counter) u1))
        )
        (match (map-get? installment-plans plan-id)
            plan-data (let (
                    (next-installment-number (+ (get installments-paid plan-data) u1))
                    (installment-amount (get installment-amount plan-data))
                )
                (asserts! (get is-active plan-data) ERR_INSTALLMENT_NOT_FOUND)
                (asserts! (is-eq (get taxpayer plan-data) tx-sender)
                    ERR_UNAUTHORIZED
                )
                (asserts!
                    (<= next-installment-number
                        (get total-installments plan-data)
                    )
                    ERR_INSTALLMENT_ALREADY_PAID
                )
                (asserts!
                    (is-none (map-get? installment-payments {
                        plan-id: plan-id,
                        installment-number: next-installment-number,
                    }))
                    ERR_INSTALLMENT_ALREADY_PAID
                )
                (try! (stx-transfer? installment-amount tx-sender
                    (as-contract tx-sender)
                ))
                (map-set installment-payments {
                    plan-id: plan-id,
                    installment-number: next-installment-number,
                } {
                    amount: installment-amount,
                    payment-block: current-block,
                    is-paid: true,
                })
                (map-set tax-payments payment-id {
                    taxpayer: tx-sender,
                    amount: installment-amount,
                    block-height: current-block,
                    tax-type: "installment",
                    is-penalty: false,
                })
                (var-set payment-counter payment-id)
                (var-set total-collected
                    (+ (var-get total-collected) installment-amount)
                )
                (let (
                        (updated-installments-paid (+ (get installments-paid plan-data) u1))
                        (is-complete (>= updated-installments-paid
                            (get total-installments plan-data)
                        ))
                    )
                    (map-set installment-plans plan-id
                        (merge plan-data {
                            installments-paid: updated-installments-paid,
                            next-due-block: (if is-complete
                                u0
                                (+ current-block (get frequency-blocks plan-data))
                            ),
                            is-active: (not is-complete),
                        })
                    )
                    (match (map-get? taxpayers tx-sender)
                        taxpayer-data (begin
                            (map-set taxpayers tx-sender
                                (merge taxpayer-data {
                                    amount-paid: (+ (get amount-paid taxpayer-data)
                                        installment-amount
                                    ),
                                    last-payment-block: current-block,
                                })
                            )
                            (ok payment-id)
                        )
                        ERR_NOT_FOUND
                    )
                )
            )
            ERR_INSTALLMENT_NOT_FOUND
        )
    )
)

(define-public (cancel-installment-plan (plan-id uint))
    (begin
        (asserts! (is-eq tx-sender (var-get contract-owner)) ERR_UNAUTHORIZED)
        (match (map-get? installment-plans plan-id)
            plan-data (begin
                (map-set installment-plans plan-id
                    (merge plan-data { is-active: false })
                )
                (ok true)
            )
            ERR_INSTALLMENT_NOT_FOUND
        )
    )
)

(define-public (request-refund)
    (let (
            (refund-id (+ (var-get refund-counter) u1))
            (current-block stacks-block-height)
            (refund-amount (unwrap! (calculate-refund-amount tx-sender) ERR_INVALID_AMOUNT))
        )
        (asserts! (> refund-amount u0) ERR_NO_REFUND_DUE)
        (asserts! (is-refund-eligible tx-sender) ERR_NO_REFUND_DUE)
        (match (map-get? taxpayers tx-sender)
            taxpayer-data (begin
                (asserts! (get is-registered taxpayer-data) ERR_NOT_FOUND)
                (map-set refund-requests refund-id {
                    taxpayer: tx-sender,
                    refund-amount: refund-amount,
                    request-block: current-block,
                    is-approved: false,
                    is-processed: false,
                    approval-block: u0,
                    processed-block: u0,
                })
                (var-set refund-counter refund-id)
                (ok refund-id)
            )
            ERR_NOT_FOUND
        )
    )
)

(define-public (approve-refund (refund-id uint))
    (let ((current-block stacks-block-height))
        (asserts! (is-eq tx-sender (var-get contract-owner)) ERR_UNAUTHORIZED)
        (match (map-get? refund-requests refund-id)
            refund-data (begin
                (asserts! (not (get is-approved refund-data))
                    ERR_REFUND_ALREADY_REQUESTED
                )
                (asserts! (not (get is-processed refund-data))
                    ERR_REFUND_ALREADY_REQUESTED
                )
                (map-set refund-requests refund-id
                    (merge refund-data {
                        is-approved: true,
                        approval-block: current-block,
                    })
                )
                (ok true)
            )
            ERR_REFUND_NOT_FOUND
        )
    )
)

(define-public (process-refund (refund-id uint))
    (let ((current-block stacks-block-height))
        (match (map-get? refund-requests refund-id)
            refund-data (let (
                    (taxpayer (get taxpayer refund-data))
                    (refund-amount (get refund-amount refund-data))
                )
                (asserts! (get is-approved refund-data) ERR_REFUND_NOT_APPROVED)
                (asserts! (not (get is-processed refund-data))
                    ERR_REFUND_ALREADY_REQUESTED
                )
                (asserts!
                    (or
                        (is-eq tx-sender (var-get contract-owner))
                        (is-eq tx-sender taxpayer)
                    )
                    ERR_UNAUTHORIZED
                )
                (asserts!
                    (<= refund-amount (stx-get-balance (as-contract tx-sender)))
                    ERR_INSUFFICIENT_BALANCE
                )
                (try! (as-contract (stx-transfer? refund-amount tx-sender taxpayer)))
                (map-set refund-requests refund-id
                    (merge refund-data {
                        is-processed: true,
                        processed-block: current-block,
                    })
                )
                (match (map-get? taxpayers taxpayer)
                    taxpayer-data (begin
                        (map-set taxpayers taxpayer
                            (merge taxpayer-data { amount-paid: (- (get amount-paid taxpayer-data) refund-amount) })
                        )
                        (ok refund-id)
                    )
                    ERR_NOT_FOUND
                )
            )
            ERR_REFUND_NOT_FOUND
        )
    )
)
