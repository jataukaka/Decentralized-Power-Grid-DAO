# ⚡ Decentralized Power Grid DAO

A blockchain-based decentralized autonomous organization for managing a peer-to-peer energy trading network on the Stacks blockchain.

## 🌟 Features

### 🔋 Energy Management
- **Producer Registration**: Energy producers can register with their capacity
- **Consumer Registration**: Energy consumers can join the network
- **Energy Production**: Track and mint power tokens for energy produced
- **Energy Trading**: Create and execute peer-to-peer energy trades

### 🏛️ DAO Governance
- **Proposal Creation**: Submit governance proposals for network decisions
- **Voting System**: Token-weighted voting on proposals
- **Proposal Execution**: Automatic execution of approved proposals
- **Treasury Management**: Collective fund management

### 💰 Token Economy
- **Power Token**: Represents energy units in the grid
- **Governance Token**: Provides voting rights in the DAO
- **Reputation System**: Track producer reliability and performance

## 🚀 Getting Started

### Prerequisites
- [Clarinet](https://docs.hiro.so/clarinet) installed
- Stacks wallet for interaction

### Installation
```bash
git clone <repository-url>
cd Decentralized-Power-Grid-DAO
clarinet check
```

## 📋 Usage

### For Energy Producers 🏭

#### Register as Producer
```clarity
(contract-call? .Decentralized-Power-Grid-DAO register-producer u1000)
```
- `u1000`: Your energy production capacity

#### Produce Energy
```clarity
(contract-call? .Decentralized-Power-Grid-DAO produce-energy u500)
```
- `u500`: Amount of energy produced

#### Create Energy Trade
```clarity
(contract-call? .Decentralized-Power-Grid-DAO create-energy-trade u100 u50)
```
- `u100`: Energy amount to sell
- `u50`: Price per unit in microSTX

### For Energy Consumers 🏠

#### Register as Consumer
```clarity
(contract-call? .Decentralized-Power-Grid-DAO register-consumer)
```

#### Buy Energy
```clarity
(contract-call? .Decentralized-Power-Grid-DAO buy-energy u1)
```
- `u1`: Trade ID to purchase

### For DAO Governance 🗳️

#### Create Proposal
```clarity
(contract-call? .Decentralized-Power-Grid-DAO create-proposal 
  u"Grid Upgrade" 
  u"Proposal to upgrade the main power lines" 
  "infrastructure")
```

#### Vote on Proposal
```clarity
(contract-call? .Decentralized-Power-Grid-DAO vote-on-proposal u1 true)
```
- `u1`: Proposal ID
- `true`: Vote in favor (false for against)

#### Execute Proposal
```clarity
(contract-call? .Decentralized-Power-Grid-DAO execute-proposal u1)
```

## 📊 Read-Only Functions

### Check Balances
```clarity
(contract-call? .Decentralized-Power-Grid-DAO get-power-token-balance 'SP...)
(contract-call? .Decentralized-Power-Grid-DAO get-governance-token-balance 'SP...)
```

### View Network Stats
```clarity
(contract-call? .Decentralized-Power-Grid-DAO get-dao-stats)
```

### Check Producer/Consumer Status
```clarity
(contract-call? .Decentralized-Power-Grid-DAO get-producer 'SP...)
(contract-call? .Decentralized-Power-Grid-DAO get-consumer 'SP...)
```

### View Trades and Proposals
```clarity
(contract-call? .Decentralized-Power-Grid-DAO get-energy-trade u1)
(contract-call? .Decentralized-Power-Grid-DAO get-proposal u1)
```

## 🔧 Testing

Run the test suite:
```bash
npm install
npm test
```

## 🏗️ Contract Architecture

### Data Structures
- **Producers Map**: Stores producer capacity, production history, and reputation
- **Consumers Map**: Tracks consumer usage and credits
- **Energy Trades Map**: Records all energy trading transactions
- **Proposals Map**: Governance proposals and voting results
- **Votes Map**: Individual voting records

### Token System
- **Power Token (FT)**: Fungible token representing energy units
- **Governance Token (FT)**: Voting rights token for DAO participation

### Key Variables
- `next-trade-id`: Incrementing trade identifier
- `next-proposal-id`: Incrementing proposal identifier
- `dao-treasury`: Collective funds from trading fees
- `voting-duration`: Duration for proposal voting (default: 1440 blocks)

## 🛡️ Security Features

- Producer capacity validation
- Balance checks before transfers
- Vote uniqueness enforcement
- Proposal timing validation
- Owner-only administrative functions

## 📈 Economic Model

- **Producer Rewards**: Earn power tokens for energy production
- **Trading Fees**: 1% of trade value goes to DAO treasury
- **Governance Incentives**: Governance tokens for network participation
- **Reputation System**: Producer reliability scoring


## 📄 License

This project is open-source and available under the MIT License.

---

*Built with ❤️ on Stacks blockchain for a decentralized energy future* 🌍⚡
