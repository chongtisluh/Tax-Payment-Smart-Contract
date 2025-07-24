# 💰 Tax Payment Smart Contract

A comprehensive blockchain-based tax collection and management system built on the Stacks blockchain using Clarity smart contracts.

## 🌟 Features

- 📊 **Tax Registration**: Register taxpayers with customizable tax obligations
- 💳 **Secure Payments**: Process tax payments directly on-chain  
- 🏦 **Multiple Tax Types**: Support for different tax categories with custom rates
- ⚡ **Penalty System**: Automatic penalty calculation for overdue payments
- 🔒 **Admin Controls**: Owner-only functions for system management
- 📈 **Real-time Tracking**: Monitor payment status and balances
- 💸 **Fund Management**: Secure withdrawal system for collected taxes

## 🚀 Quick Start

### Prerequisites
- [Clarinet](https://github.com/hirosystems/clarinet) installed
- [Node.js](https://nodejs.org/) for testing

### Installation

```bash
git clone <repository-url>
cd Tax-Payment-Smart-Contract
clarinet check
```

### Testing
```bash
npm install
npm test
```

## 📋 Contract Functions

### 👤 Taxpayer Functions

#### `pay-tax`
Make a tax payment for a specific tax type.
```clarity
(contract-call? .Tax-Payment-Smart-Contract pay-tax u1000000 "income-tax")
```

#### `pay-penalty`
Pay penalty fees for overdue tax payments.
```clarity
(contract-call? .Tax-Payment-Smart-Contract pay-penalty)
```

### 🔍 Read-Only Functions

#### `get-taxpayer-info`
Get complete taxpayer information.
```clarity
(contract-call? .Tax-Payment-Smart-Contract get-taxpayer-info 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7)
```

#### `get-payment-status`
Check payment status and remaining balance.
```clarity
(contract-call? .Tax-Payment-Smart-Contract get-payment-status 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7)
```

#### `calculate-tax-owed`
Calculate tax amount based on income and tax type.
```clarity
(contract-call? .Tax-Payment-Smart-Contract calculate-tax-owed 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7 u500000 "income-tax")
```

#### `calculate-penalty`
Calculate penalty amount for a taxpayer.
```clarity
(contract-call? .Tax-Payment-Smart-Contract calculate-penalty 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7)
```

### 🔐 Admin Functions (Owner Only)

#### `register-taxpayer`
Register a new taxpayer with tax obligations.
```clarity
(contract-call? .Tax-Payment-Smart-Contract register-taxpayer 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7 u2000000 "income-tax")
```

#### `set-tax-rate`
Set tax rate for a specific tax type.
```clarity
(contract-call? .Tax-Payment-Smart-Contract set-tax-rate "property-tax" u20)
```

#### `update-default-tax-rate`
Update the default tax rate.
```clarity
(contract-call? .Tax-Payment-Smart-Contract update-default-tax-rate u18)
```

#### `withdraw-funds`
Withdraw collected tax funds.
```clarity
(contract-call? .Tax-Payment-Smart-Contract withdraw-funds u1000000 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7)
```

## 💡 Usage Examples

### 🏛️ Government Agency Setup
1. Deploy the contract
2. Set tax rates for different categories:
   ```clarity
   (contract-call? .Tax-Payment-Smart-Contract set-tax-rate "income-tax" u25)
   (contract-call? .Tax-Payment-Smart-Contract set-tax-rate "property-tax" u15)
   ```
3. Register taxpayers with their obligations

### 👨‍💼 Taxpayer Workflow
1. Check your tax status:
   ```clarity
   (contract-call? .Tax-Payment-Smart-Contract get-payment-status tx-sender)
   ```
2. Make a payment:
   ```clarity
   (contract-call? .Tax-Payment-Smart-Contract pay-tax u500000 "income-tax")
   ```
3. Pay penalties if overdue:
   ```clarity
   (contract-call? .Tax-Payment-Smart-Contract pay-penalty)
   ```

## 📊 Data Structures

### Taxpayer Record
```clarity
{
    tax-owed: uint,           ; Total tax amount owed
    amount-paid: uint,        ; Amount already paid
    last-payment-block: uint, ; Block height of last payment
    tax-rate: uint,          ; Individual tax rate
    is-registered: bool,      ; Registration status
    penalty-applied: bool     ; Whether penalty has been applied
}
```

### Payment Record
```clarity
{
    taxpayer: principal,      ; Address of taxpayer
    amount: uint,            ; Payment amount
    block-height: uint,      ; When payment was made
    tax-type: string-ascii,  ; Type of tax paid
    is-penalty: bool         ; Whether this was a penalty payment
}
```

## ⚠️ Error Codes

| Code | Description |
|------|-------------|
| `u100` | Unauthorized access |
| `u101` | Invalid amount |
| `u102` | Already paid |
| `u103` | Taxpayer not found |
| `u104` | Invalid tax rate |
| `u105` | Payment expired |
| `u106` | Insufficient balance |

## 🏗️ System Configuration

- **Default Tax Rate**: 15%
- **Payment Deadline**: 52,560 blocks (~1 year)
- **Penalty Rate**: 5%
- **Maximum Tax Rate**: 100%
- **Maximum Penalty Rate**: 50%

## 🔒 Security Features

- ✅ Owner-only administrative functions
- ✅ Input validation and sanitization
- ✅ Secure fund transfers
- ✅ Overflow protection
- ✅ Access control mechanisms

## 🛠️ Development

### Running Tests
```bash
npm test
```

### Contract Validation
```bash
clarinet check
```

### Local Development
```bash
clarinet console
```

## 📝 License

This project is licensed under the MIT License.

## 🤝 Contributing

1. Fork the repository
2. Create your feature branch
3. Commit your changes
4. Push to the branch
5. Create a Pull Request

## 📞 Support

For questions and support, please open an issue in the repository.

---

*Built with ❤️ using Stacks blockchain and Clarity smart contracts*
