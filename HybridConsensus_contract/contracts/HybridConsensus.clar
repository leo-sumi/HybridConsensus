
;; title: HybridConsensus
;; version: 1.0.0
;; summary: Cross-chain AMM liquidity pool leveraging Bitcoin and Stacks consensus
;; description: A decentralized AMM that enables cross-chain liquidity between Bitcoin and Stacks tokens

;; traits
;; Define a local fungible token trait (SIP-010 compatible)
(define-trait ft-trait
  (
    (transfer (uint principal principal (optional (buff 34))) (response bool uint))
    (get-name () (response (string-ascii 32) uint))
    (get-symbol () (response (string-ascii 32) uint))
    (get-decimals () (response uint uint))
    (get-balance (principal) (response uint uint))
    (get-total-supply () (response uint uint))
    (get-token-uri () (response (optional (string-utf8 256)) uint))
  )
)

;; token definitions
(define-fungible-token lp-token)

;; constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u401))
(define-constant ERR-INSUFFICIENT-LIQUIDITY (err u402))
(define-constant ERR-SLIPPAGE-TOO-HIGH (err u403))
(define-constant ERR-INVALID-AMOUNT (err u404))
(define-constant ERR-POOL-NOT-EXISTS (err u405))
(define-constant ERR-INSUFFICIENT-BALANCE (err u406))
(define-constant ERR-ZERO-AMOUNT (err u407))
(define-constant ERR-IDENTICAL-TOKENS (err u408))

(define-constant PRECISION u1000000) ;; 6 decimal precision
(define-constant MIN-LIQUIDITY u1000) ;; Minimum liquidity lock
(define-constant FEE-RATE u30) ;; 0.3% fee (30/10000)

;; data vars
(define-data-var protocol-fee-enabled bool false)
(define-data-var protocol-fee-rate uint u5) ;; 0.05% (5/10000)
(define-data-var total-pools uint u0)

;; data maps
(define-map pools
  { token-a: principal, token-b: principal }
  {
    reserve-a: uint,
    reserve-b: uint,
    total-supply: uint,
    k-constant: uint,
    fee-accumulated-a: uint,
    fee-accumulated-b: uint,
    last-update: uint
  }
)

(define-map user-liquidity
  { pool-id: { token-a: principal, token-b: principal }, user: principal }
  { lp-tokens: uint }
)

(define-map authorized-operators principal bool)

;; public functions

;; Initialize a new liquidity pool
(define-public (create-pool (token-a <ft-trait>) (token-b <ft-trait>) (amount-a uint) (amount-b uint))
  (let (
    (token-a-contract (contract-of token-a))
    (token-b-contract (contract-of token-b))
    (pool-key { token-a: token-a-contract, token-b: token-b-contract })
    (sorted-key (if (< (principal-to-uint token-a-contract) (principal-to-uint token-b-contract))
                    { token-a: token-a-contract, token-b: token-b-contract }
                    { token-a: token-b-contract, token-b: token-a-contract }))
  )
    (asserts! (not (is-eq token-a-contract token-b-contract)) ERR-IDENTICAL-TOKENS)
    (asserts! (> amount-a u0) ERR-ZERO-AMOUNT)
    (asserts! (> amount-b u0) ERR-ZERO-AMOUNT)
    (asserts! (is-none (map-get? pools sorted-key)) ERR-POOL-NOT-EXISTS)

    (let (
      (initial-liquidity (pow-sqrt (* amount-a amount-b)))
      (k-constant (* amount-a amount-b))
    )
      (asserts! (>= initial-liquidity MIN-LIQUIDITY) ERR-INSUFFICIENT-LIQUIDITY)

      ;; Transfer tokens from user
      (try! (contract-call? token-a transfer amount-a tx-sender (as-contract tx-sender) none))
      (try! (contract-call? token-b transfer amount-b tx-sender (as-contract tx-sender) none))

      ;; Create pool
      (map-set pools sorted-key {
        reserve-a: amount-a,
        reserve-b: amount-b,
        total-supply: initial-liquidity,
        k-constant: k-constant,
        fee-accumulated-a: u0,
        fee-accumulated-b: u0,
        last-update: block-height
      })

      ;; Mint LP tokens (minus minimum liquidity lock)
      (try! (ft-mint? lp-token (- initial-liquidity MIN-LIQUIDITY) tx-sender))

      ;; Update user liquidity
      (map-set user-liquidity
        { pool-id: sorted-key, user: tx-sender }
        { lp-tokens: (- initial-liquidity MIN-LIQUIDITY) })

      ;; Update total pools
      (var-set total-pools (+ (var-get total-pools) u1))

      (ok sorted-key)
    )
  )
)

;; Add liquidity to existing pool
(define-public (add-liquidity
  (token-a <ft-trait>)
  (token-b <ft-trait>)
  (amount-a-desired uint)
  (amount-b-desired uint)
  (amount-a-min uint)
  (amount-b-min uint))
  (let (
    (token-a-contract (contract-of token-a))
    (token-b-contract (contract-of token-b))
    (sorted-key (if (< (principal-to-uint token-a-contract) (principal-to-uint token-b-contract))
                    { token-a: token-a-contract, token-b: token-b-contract }
                    { token-a: token-b-contract, token-b: token-a-contract }))
    (pool-data (unwrap! (map-get? pools sorted-key) ERR-POOL-NOT-EXISTS))
  )
    (let (
      (reserve-a (get reserve-a pool-data))
      (reserve-b (get reserve-b pool-data))
      (total-supply (get total-supply pool-data))
      (amount-b-optimal (/ (* amount-a-desired reserve-b) reserve-a))
      (amount-a-optimal (/ (* amount-b-desired reserve-a) reserve-b))
    )
      (let (
        (amount-a-final (if (<= amount-b-optimal amount-b-desired)
                          amount-a-desired
                          amount-a-optimal))
        (amount-b-final (if (<= amount-b-optimal amount-b-desired)
                          amount-b-optimal
                          amount-b-desired))
      )
        (asserts! (>= amount-a-final amount-a-min) ERR-SLIPPAGE-TOO-HIGH)
        (asserts! (>= amount-b-final amount-b-min) ERR-SLIPPAGE-TOO-HIGH)

        (let (
          (liquidity (min (/ (* amount-a-final total-supply) reserve-a)
                         (/ (* amount-b-final total-supply) reserve-b)))
        )
          ;; Transfer tokens
          (try! (contract-call? token-a transfer amount-a-final tx-sender (as-contract tx-sender) none))
          (try! (contract-call? token-b transfer amount-b-final tx-sender (as-contract tx-sender) none))

          ;; Update pool reserves
          (map-set pools sorted-key
            (merge pool-data {
              reserve-a: (+ reserve-a amount-a-final),
              reserve-b: (+ reserve-b amount-b-final),
              total-supply: (+ total-supply liquidity),
              k-constant: (* (+ reserve-a amount-a-final) (+ reserve-b amount-b-final)),
              last-update: block-height
            }))

          ;; Mint LP tokens
          (try! (ft-mint? lp-token liquidity tx-sender))

          ;; Update user liquidity
          (let (
            (current-lp (default-to u0 (get lp-tokens (map-get? user-liquidity { pool-id: sorted-key, user: tx-sender }))))
          )
            (map-set user-liquidity
              { pool-id: sorted-key, user: tx-sender }
              { lp-tokens: (+ current-lp liquidity) })
          )

          (ok { amount-a: amount-a-final, amount-b: amount-b-final, liquidity: liquidity })
        )
      )
    )
  )
)

;; Remove liquidity from pool
(define-public (remove-liquidity
  (token-a <ft-trait>)
  (token-b <ft-trait>)
  (liquidity uint)
  (amount-a-min uint)
  (amount-b-min uint))
  (let (
    (token-a-contract (contract-of token-a))
    (token-b-contract (contract-of token-b))
    (sorted-key (if (< (principal-to-uint token-a-contract) (principal-to-uint token-b-contract))
                    { token-a: token-a-contract, token-b: token-b-contract }
                    { token-a: token-b-contract, token-b: token-a-contract }))
    (pool-data (unwrap! (map-get? pools sorted-key) ERR-POOL-NOT-EXISTS))
    (user-lp-data (unwrap! (map-get? user-liquidity { pool-id: sorted-key, user: tx-sender }) ERR-INSUFFICIENT-BALANCE))
  )
    (asserts! (>= (get lp-tokens user-lp-data) liquidity) ERR-INSUFFICIENT-BALANCE)

    (let (
      (reserve-a (get reserve-a pool-data))
      (reserve-b (get reserve-b pool-data))
      (total-supply (get total-supply pool-data))
      (amount-a (/ (* liquidity reserve-a) total-supply))
      (amount-b (/ (* liquidity reserve-b) total-supply))
    )
      (asserts! (>= amount-a amount-a-min) ERR-SLIPPAGE-TOO-HIGH)
      (asserts! (>= amount-b amount-b-min) ERR-SLIPPAGE-TOO-HIGH)

      ;; Burn LP tokens
      (try! (ft-burn? lp-token liquidity tx-sender))

      ;; Update pool reserves
      (map-set pools sorted-key
        (merge pool-data {
          reserve-a: (- reserve-a amount-a),
          reserve-b: (- reserve-b amount-b),
          total-supply: (- total-supply liquidity),
          k-constant: (* (- reserve-a amount-a) (- reserve-b amount-b)),
          last-update: block-height
        }))

      ;; Transfer tokens back to user
      (try! (as-contract (contract-call? token-a transfer amount-a tx-sender tx-sender none)))
      (try! (as-contract (contract-call? token-b transfer amount-b tx-sender tx-sender none)))

      ;; Update user liquidity
      (map-set user-liquidity
        { pool-id: sorted-key, user: tx-sender }
        { lp-tokens: (- (get lp-tokens user-lp-data) liquidity) })

      (ok { amount-a: amount-a, amount-b: amount-b })
    )
  )
)

;; Swap tokens
(define-public (swap-exact-tokens-for-tokens
  (token-in <ft-trait>)
  (token-out <ft-trait>)
  (amount-in uint)
  (amount-out-min uint))
  (let (
    (token-in-contract (contract-of token-in))
    (token-out-contract (contract-of token-out))
    (is-a-to-b (< (principal-to-uint token-in-contract) (principal-to-uint token-out-contract)))
    (sorted-key (if is-a-to-b
                    { token-a: token-in-contract, token-b: token-out-contract }
                    { token-a: token-out-contract, token-b: token-in-contract }))
    (pool-data (unwrap! (map-get? pools sorted-key) ERR-POOL-NOT-EXISTS))
  )
    (asserts! (> amount-in u0) ERR-ZERO-AMOUNT)
    (asserts! (not (is-eq token-in-contract token-out-contract)) ERR-IDENTICAL-TOKENS)

    (let (
      (reserve-in (if is-a-to-b (get reserve-a pool-data) (get reserve-b pool-data)))
      (reserve-out (if is-a-to-b (get reserve-b pool-data) (get reserve-a pool-data)))
      (amount-in-with-fee (- amount-in (/ (* amount-in FEE-RATE) u10000)))
      (amount-out (/ (* amount-in-with-fee reserve-out) (+ reserve-in amount-in-with-fee)))
    )
      (asserts! (>= amount-out amount-out-min) ERR-SLIPPAGE-TOO-HIGH)
      (asserts! (< amount-out reserve-out) ERR-INSUFFICIENT-LIQUIDITY)

      ;; Transfer tokens
      (try! (contract-call? token-in transfer amount-in tx-sender (as-contract tx-sender) none))
      (try! (as-contract (contract-call? token-out transfer amount-out tx-sender tx-sender none)))

      ;; Update reserves
      (let (
        (new-reserve-in (+ reserve-in amount-in))
        (new-reserve-out (- reserve-out amount-out))
        (fee-amount (- amount-in amount-in-with-fee))
      )
        (map-set pools sorted-key
          (merge pool-data {
            reserve-a: (if is-a-to-b new-reserve-in new-reserve-out),
            reserve-b: (if is-a-to-b new-reserve-out new-reserve-in),
            fee-accumulated-a: (+ (get fee-accumulated-a pool-data) (if is-a-to-b fee-amount u0)),
            fee-accumulated-b: (+ (get fee-accumulated-b pool-data) (if is-a-to-b u0 fee-amount)),
            last-update: block-height
          }))
      )

      (ok amount-out)
    )
  )
)

;; read only functions

;; Get pool information
(define-read-only (get-pool-info (token-a principal) (token-b principal))
  (let (
    (sorted-key (if (< (principal-to-uint token-a) (principal-to-uint token-b))
                    { token-a: token-a, token-b: token-b }
                    { token-a: token-b, token-b: token-a }))
  )
    (map-get? pools sorted-key)
  )
)

;; Get user liquidity position
(define-read-only (get-user-liquidity (token-a principal) (token-b principal) (user principal))
  (let (
    (sorted-key (if (< (principal-to-uint token-a) (principal-to-uint token-b))
                    { token-a: token-a, token-b: token-b }
                    { token-a: token-b, token-b: token-a }))
  )
    (map-get? user-liquidity { pool-id: sorted-key, user: user })
  )
)

;; Calculate swap output amount
(define-read-only (get-amount-out (amount-in uint) (reserve-in uint) (reserve-out uint))
  (if (or (is-eq amount-in u0) (is-eq reserve-in u0) (is-eq reserve-out u0))
    u0
    (let (
      (amount-in-with-fee (- amount-in (/ (* amount-in FEE-RATE) u10000)))
    )
      (/ (* amount-in-with-fee reserve-out) (+ reserve-in amount-in-with-fee))
    )
  )
)

;; Get quote for adding liquidity
(define-read-only (get-liquidity-quote (token-a principal) (token-b principal) (amount-a uint))
  (let (
    (sorted-key (if (< (principal-to-uint token-a) (principal-to-uint token-b))
                    { token-a: token-a, token-b: token-b }
                    { token-a: token-b, token-b: token-a }))
    (pool-data (map-get? pools sorted-key))
  )
    (match pool-data
      pool (some (/ (* amount-a (get reserve-b pool)) (get reserve-a pool)))
      none
    )
  )
)

;; Get total number of pools
(define-read-only (get-total-pools)
  (var-get total-pools)
)

;; private functions

;; Helper function for absolute difference
(define-private (abs-diff (a uint) (b uint))
  (if (>= a b) (- a b) (- b a))
)

;; Helper function to get minimum of two uints
(define-private (min (a uint) (b uint))
  (if (<= a b) a b)
)

;; Helper function to convert principal to uint for sorting
(define-private (principal-to-uint (p principal))
  (let ((p-bytes (unwrap-panic (to-consensus-buff? p))))
    (fold + (map byte-to-uint (unwrap-panic (as-max-len? p-bytes u20))) u0)
  )
)

;; Helper function to convert byte to uint
(define-private (byte-to-uint (b (buff 1)))
  (match (index-of 0x000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f202122232425262728292a2b2c2d2e2f303132333435363738393a3b3c3d3e3f404142434445464748494a4b4c4d4e4f505152535455565758595a5b5c5d5e5f606162636465666768696a6b6c6d6e6f707172737475767778797a7b7c7d7e7f808182838485868788898a8b8c8d8e8f909192939495969798999a9b9c9d9e9fa0a1a2a3a4a5a6a7a8a9aaabacadaeafb0b1b2b3b4b5b6b7b8b9babbbcbdbebfc0c1c2c3c4c5c6c7c8c9cacbcccdcecfd0d1d2d3d4d5d6d7d8d9dadbdcdddedfe0e1e2e3e4e5e6e7e8e9eaebecedeeeff0f1f2f3f4f5f6f7f8f9fafbfcfdfeff b)
    idx idx
    u0
  )
)

;; Calculate square root using Newton's method (simplified, non-recursive)
(define-private (pow-sqrt (n uint))
  (if (is-eq n u0)
    u0
    (if (< n u4)
      u1
      (let (
        (x0 (/ n u2))
        (x1 (/ (+ x0 (/ n x0)) u2))
        (x2 (/ (+ x1 (/ n x1)) u2))
        (x3 (/ (+ x2 (/ n x2)) u2))
        (x4 (/ (+ x3 (/ n x3)) u2))
      )
        x4
      )
    )
  )
)
