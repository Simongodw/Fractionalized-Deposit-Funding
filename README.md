# Fractionalized Deposit Funding

A smart contract system that enables high-value commercial leases by allowing multiple users to pool funds for a single security deposit.

## Overview

This implementation addresses the critical need for DAOs, businesses, and multi-sig organizations to collectively fund security deposits for expensive Web3 metaverse land or physical commercial real estate leases.

## Key Features

### 🏗️ **Core Architecture**
- **Funders Registry**: Comprehensive mapping of co-signers with their contribution amounts and percentages
- **State Machine**: Robust lease lifecycle management (Pending → Pending_Funding → Active → Terminated)
- **Pro-Rata Distribution**: Perfect fractional refund calculations with dust handling

### 🔒 **Security Measures**
- **Timeout Protection**: 7-day funding window with automatic refunds
- **Reentrancy Guard**: Prevents common attack vectors
- **Access Control**: Role-based permissions for lessors, funders, and owners
- **Emergency Functions**: Owner-controlled emergency refund mechanisms

### 💰 **Financial Logic**
- **Micro-Crowdfunding**: Each co-signer contributes their exact target amount
- **Cryptographic Signatures**: Contribution implies agreement to lease terms
- **Dust Handling**: Remaining stroops assigned to primary leaseholder
- **Event Emission**: Comprehensive audit trail with FractionalDepositSecured events

## Contract Architecture

### State Management
```
Pending → Pending_Funding → Active → Terminated/Expired
```

### Key Functions

#### `initializeLease()`
- Creates new lease agreement with fractional funding structure
- Validates that funder amounts sum to total deposit requirement
- Sets up Funders_Registry with contribution percentages

#### `contributeDeposit()`
- Accepts exact target amount contributions from registered funders
- Automatically transitions lease to Active when fully funded
- Emits FunderContribution events for tracking

#### `handleFundingTimeout()`
- Automatically refunds all contributors if funding deadline passes
- Prevents malicious co-signers from holding funds hostage

#### `terminateLease()`
- Lessor-controlled lease termination
- Distributes refunds pro-rata across all fractional depositors
- Handles edge cases with dust distribution

## Integration Test Results

The contract includes comprehensive integration tests simulating:

✅ **5-Wallet Funding Scenario**
- Multiple wallets contributing different amounts
- Random contribution order verification
- Automatic lease activation upon full funding

✅ **Pro-Rata Refund Distribution**
- Perfect fractional refund calculations
- Dust handling for rounding errors
- All funders receive exact proportional returns

✅ **Security Edge Cases**
- Funding timeout with partial contributions
- Emergency refund mechanisms
- Reentrancy attack prevention

## Acceptance Criteria Verification

### ✅ Acceptance 1: Decentralized Security Deposits
- Multiple users can pool funds for single deposits
- Supports DAOs and corporate multi-sigs
- Flexible contribution structures

### ✅ Acceptance 2: State Machine Accuracy
- Individual contributions tracked precisely
- Timeout safeguards protect all participants
- State transitions are atomic and reversible

### ✅ Acceptance 3: Perfect Pro-Rata Refunds
- Refunds calculated exactly based on contribution percentages
- Slashing penalties distributed fairly
- Edge case dust handled securely

## Usage Example

```javascript
// Initialize lease with 5 co-signers
const funderPubkeys = [addr1, addr2, addr3, addr4, addr5];
const funderAmounts = [
  ethers.parseEther("2"),    // 20%
  ethers.parseEther("1.5"),  // 15%
  ethers.parseEther("3"),    // 30%
  ethers.parseEther("2.5"),  // 25%
  ethers.parseEther("1")     // 10%
];

const leaseId = await leaseAgreement.initializeLease(
  lesseeAddress,
  lessorAddress,
  ethers.parseEther("10"), // Total deposit
  365 * 24 * 60 * 60,     // 1 year lease
  funderPubkeys,
  funderAmounts
);

// Each funder contributes their target amount
await leaseAgreement.connect(funder1).contributeDeposit(leaseId, {
  value: ethers.parseEther("2")
});

// Lease automatically activates when fully funded
// Refunds available pro-rata on termination
```

## Installation & Deployment

```bash
# Install dependencies
npm install

# Compile contracts
npm run compile

# Run tests
npm run test

# Deploy to local network
npm run deploy

# Run local node
npm run node
```

## Security Considerations

1. **Funding Timeout**: Prevents indefinite holding of partial funds
2. **Access Control**: Strict role-based permissions
3. **Reentrancy Protection**: All state-changing functions guarded
4. **Emergency Functions**: Owner override for edge cases
5. **Event Logging**: Complete audit trail for all operations

## Gas Optimization

- **Packed Structs**: Optimized storage layout for efficiency
- **Basis Points**: Integer arithmetic for percentage calculations
- **Batch Operations**: Minimal external calls where possible
- **Event Efficiency**: Optimized event structures

## Future Enhancements

- **Dynamic Funding**: Allow contribution amount adjustments
- **Multi-Lease Support**: Portfolio management for organizations
- **Integration Layer**: API connections to property management systems
- **Governance**: DAO voting on lease terms and conditions

## License

MIT License - see LICENSE file for details.

## Contributing

Please review the security considerations and test coverage before submitting pull requests. All changes must maintain the strict security guarantees of the fractional funding system.
