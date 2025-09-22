# HybridConsensus

A cross-chain AMM liquidity pool leveraging Bitcoin and Stacks consensus for decentralized token exchanges with enhanced security and interoperability.

## Description

HybridConsensus is a decentralized Automated Market Maker (AMM) built on the Stacks blockchain that enables seamless cross-chain liquidity between Bitcoin and Stacks tokens. The protocol implements a constant product formula (x * y = k) to provide efficient token swaps while maintaining price stability through automated market mechanisms.

## Features

- **Cross-Chain Liquidity**: Native support for Bitcoin and Stacks token pairs
- **Automated Market Making**: Constant product formula for price discovery
- **Liquidity Mining**: LP token rewards for liquidity providers
- **Slippage Protection**: Built-in slippage tolerance mechanisms
- **Fee Structure**: 0.3% trading fees with optional protocol fees
- **Gas Optimization**: Efficient contract design for minimal transaction costs
- **Security First**: Comprehensive error handling and validation
- **SIP-010 Compatible**: Full compliance with Stacks token standards

## Technical Specifications

- **Blockchain**: Stacks (Layer 2 for Bitcoin)
- **Language**: Clarity
- **Clarity Version**: 2
- **Epoch**: 2.5
- **Token Standard**: SIP-010 (Fungible Token Trait)
- **Precision**: 6 decimal places (1,000,000)
- **Minimum Liquidity**: 1,000 units (prevents division by zero)
- **Trading Fee**: 0.3% (30 basis points)
- **Protocol Fee**: 0.05% (optional, configurable)

## Architecture

### Core Components

1. **Liquidity Pools**: Token pair reserves with automated pricing
2. **LP Tokens**: Fungible tokens representing pool ownership
3. **Fee Mechanism**: Trading fees accumulated for liquidity providers
4. **Slippage Protection**: Minimum output validation for all operations

### Key Functions

#### Pool Management
- `create-pool`: Initialize new token pairs
- `add-liquidity`: Provide liquidity and receive LP tokens
- `remove-liquidity`: Burn LP tokens to withdraw underlying assets

#### Trading
- `swap-exact-tokens-for-tokens`: Exchange tokens with slippage protection

#### Information
- `get-pool-info`: Retrieve pool reserves and statistics
- `get-user-liquidity`: Check user's LP token balance
- `get-amount-out`: Calculate swap output amounts
- `get-liquidity-quote`: Estimate required token B for given token A

## Installation

### Prerequisites

- [Clarinet CLI](https://docs.hiro.so/clarinet)
- Node.js 18+
- npm or yarn

### Setup

1. Clone the repository:
```bash
git clone <repository-url>
cd HybridConsensus
```

2. Install dependencies:
```bash
cd HybridConsensus_contract
npm install
```

3. Initialize Clarinet:
```bash
clarinet check
```

4. Run tests:
```bash
npm test
```

## Usage Examples

### Creating a New Pool

```clarity
;; Create a new STX/Token pool
(contract-call? .HybridConsensus create-pool
  .stx-token
  .my-token
  u1000000  ;; 1 STX (6 decimals)
  u2000000  ;; 2 Token (6 decimals)
)
```

### Adding Liquidity

```clarity
;; Add liquidity to existing pool
(contract-call? .HybridConsensus add-liquidity
  .stx-token
  .my-token
  u500000   ;; Desired STX amount
  u1000000  ;; Desired Token amount
  u450000   ;; Minimum STX (10% slippage)
  u900000   ;; Minimum Token (10% slippage)
)
```

### Token Swapping

```clarity
;; Swap 1 STX for tokens
(contract-call? .HybridConsensus swap-exact-tokens-for-tokens
  .stx-token     ;; Token in
  .my-token      ;; Token out
  u1000000       ;; Amount in (1 STX)
  u1800000       ;; Minimum out (10% slippage)
)
```

### Removing Liquidity

```clarity
;; Remove liquidity from pool
(contract-call? .HybridConsensus remove-liquidity
  .stx-token
  .my-token
  u100000   ;; LP tokens to burn
  u90000    ;; Minimum STX out
  u180000   ;; Minimum Token out
)
```

## Contract Functions Documentation

### Public Functions

#### create-pool
Creates a new liquidity pool for a token pair.
- **Parameters**: `token-a`, `token-b`, `amount-a`, `amount-b`
- **Returns**: Pool key identifier
- **Errors**: `ERR-IDENTICAL-TOKENS`, `ERR-ZERO-AMOUNT`, `ERR-INSUFFICIENT-LIQUIDITY`

#### add-liquidity
Adds liquidity to an existing pool with slippage protection.
- **Parameters**: `token-a`, `token-b`, `amount-a-desired`, `amount-b-desired`, `amount-a-min`, `amount-b-min`
- **Returns**: Actual amounts added and LP tokens minted
- **Errors**: `ERR-POOL-NOT-EXISTS`, `ERR-SLIPPAGE-TOO-HIGH`

#### remove-liquidity
Removes liquidity from a pool by burning LP tokens.
- **Parameters**: `token-a`, `token-b`, `liquidity`, `amount-a-min`, `amount-b-min`
- **Returns**: Amounts of tokens withdrawn
- **Errors**: `ERR-INSUFFICIENT-BALANCE`, `ERR-SLIPPAGE-TOO-HIGH`

#### swap-exact-tokens-for-tokens
Swaps an exact amount of input tokens for output tokens.
- **Parameters**: `token-in`, `token-out`, `amount-in`, `amount-out-min`
- **Returns**: Amount of tokens received
- **Errors**: `ERR-SLIPPAGE-TOO-HIGH`, `ERR-INSUFFICIENT-LIQUIDITY`

### Read-Only Functions

#### get-pool-info
Returns complete pool information including reserves and fees.
- **Parameters**: `token-a`, `token-b`
- **Returns**: Pool data structure or none

#### get-user-liquidity
Retrieves user's LP token balance for a specific pool.
- **Parameters**: `token-a`, `token-b`, `user`
- **Returns**: User liquidity data or none

#### get-amount-out
Calculates output amount for a given input (includes fees).
- **Parameters**: `amount-in`, `reserve-in`, `reserve-out`
- **Returns**: Output amount after fees

#### get-liquidity-quote
Estimates required amount of token B for a given amount of token A.
- **Parameters**: `token-a`, `token-b`, `amount-a`
- **Returns**: Estimated amount of token B needed

## Deployment Guide

### Testnet Deployment

1. Configure testnet settings in `settings/Testnet.toml`
2. Deploy contract:
```bash
clarinet deployments generate --testnet
clarinet deployments apply --testnet
```

### Mainnet Deployment

1. Configure mainnet settings in `settings/Mainnet.toml`
2. Ensure sufficient STX for deployment
3. Deploy contract:
```bash
clarinet deployments generate --mainnet
clarinet deployments apply --mainnet
```

### Verification

After deployment, verify the contract:
```bash
clarinet check --mainnet
```

## Security Notes

### Best Practices

1. **Slippage Protection**: Always set appropriate minimum output amounts
2. **Front-Running**: Use reasonable deadlines for time-sensitive operations
3. **Reentrancy**: Contract uses proper state updates before external calls
4. **Integer Overflow**: All arithmetic operations include bounds checking
5. **Access Control**: Functions validate sender permissions where required

### Known Limitations

1. **MEV Risk**: Public mempool exposes transactions to MEV extraction
2. **Impermanent Loss**: Liquidity providers face market risk
3. **Oracle Independence**: No external price feeds for validation
4. **Centralization**: Contract owner has certain administrative privileges

### Audit Recommendations

1. Comprehensive testing of edge cases
2. Formal verification of mathematical invariants
3. Gas optimization analysis
4. Integration testing with various token implementations
5. Economic modeling of fee structures

## Testing

Run the test suite:
```bash
# Run all tests
npm test

# Run tests with coverage
npm run test:report

# Watch mode for development
npm run test:watch
```

Test categories:
- Unit tests for individual functions
- Integration tests for complete workflows
- Edge case testing for boundary conditions
- Gas cost optimization tests

## Contributing

1. Fork the repository
2. Create a feature branch
3. Implement changes with tests
4. Submit a pull request

Ensure all tests pass and follow the existing code style.

## License

This project is licensed under the ISC License.

## Support

For questions and support:
- Create an issue in the repository
- Review the Clarity documentation
- Check the Stacks community forums

## Roadmap

- [ ] Multi-hop swapping support
- [ ] Time-weighted average pricing (TWAP)
- [ ] Concentrated liquidity ranges
- [ ] Cross-chain bridge integration
- [ ] Governance token implementation
- [ ] Advanced fee structures