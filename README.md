A decentralized microfinance platform enabling rural communities to pool resources and collectively guarantee small loans for members. The system creates a trust-based lending mechanism where community members stake collateral to back loans, reducing risk while providing access to capital.

## Overview

This smart contract platform allows communities to create guarantee pools where members contribute stakes to back microloans. Borrowers can request loans backed by community guarantors, and the system manages repayment schedules, interest calculations, and collateral distribution.

## Core Features

### Community Pool Management
- Create and manage community guarantee pools
- Members join pools by staking collateral
- Pool administrators oversee member admission and loan approvals
- Track total pool capacity and available guarantee amounts

### Loan Request & Approval
- Borrowers submit loan requests with terms and purpose
- Community members vote on loan applications
- Approval threshold based on pool rules
- Automated loan disbursement upon approval

### Repayment Tracking
- Scheduled repayment periods with interest calculations
- Partial and full payment processing
- Penalty mechanisms for late payments
- Automatic stake return upon successful repayment

### Collateral Management
- Proportional stake distribution across guarantors
- Collateral liquidation for defaulted loans
- Fair distribution of recovered funds
- Stake withdrawal after obligations fulfilled

## Contract Functions

### Pool Operations
- `create-pool`: Establish new community guarantee pool
- `join-pool`: Add member to existing pool with stake
- `leave-pool`: Exit pool and withdraw available stake
- `update-pool-status`: Modify pool operational status

### Loan Operations
- `request-loan`: Submit loan application with terms
- `vote-on-loan`: Cast vote for pending loan request
- `approve-loan`: Finalize approved loan and disburse funds
- `make-repayment`: Process loan payment with interest
- `default-loan`: Mark loan as defaulted and liquidate collateral

### Query Functions
- `get-pool-details`: Retrieve pool information
- `get-loan-details`: Fetch loan status and terms
- `get-member-stake`: Check member's staked amount
- `get-repayment-schedule`: View upcoming payment obligations

## Technical Details

**Contract Language**: Clarity  
**Platform**: Stacks Blockchain  
**Development Tool**: Clarinet

## Data Structures

- Community Pools (pool ID, admin, total stake, status)
- Member Stakes (pool ID, member principal, amount, locked status)
- Loan Records (borrower, amount, interest rate, term, repayment status)
- Guarantor Allocations (loan ID, guarantor, stake amount)
- Payment History (loan ID, payment amount, timestamp)

## Security Considerations

- Only pool administrators can approve members
- Loan approval requires majority consensus
- Stake remains locked until loan completion or default
- Automated collateral liquidation prevents fraud
- No external contract dependencies

## Getting Started

1. Deploy contract to Stacks blockchain
2. Create community pool with initial administrator
3. Members join pool by staking collateral
4. Borrowers submit loan requests
5. Community votes and approves viable loans
6. Monitor repayments and manage pool health

## Testing

Run contract checks:
```bash
clarinet check
```

Execute test suite:
```bash
npm test
```

## License

MIT License - See LICENSE file for details
