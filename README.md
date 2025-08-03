# 🏆 On-Chain Reputation Score

A decentralized reputation system built on Stacks blockchain that rewards good actors in DAOs, DeFi protocols, and marketplaces. Track and incentivize trustworthy behavior across Web3 ecosystems! 

## ✨ Features

- 🎯 **Multi-Category Scoring**: Rate users across DAO, DeFi, Marketplace, and Governance activities
- 💰 **Stake-Based System**: Users stake STX to participate and earn credibility
- 🏅 **Reputation Levels**: 5-tier system from Newcomer to Legend
- ✅ **Verification System**: Admin-verified users get bonus rewards
- 🎁 **Reward Pool**: Earn STX rewards based on reputation score
- 🔒 **Anti-Gaming**: Prevent self-rating and require stake for participation

## 🚀 Quick Start

### Initialize as a User
```clarity
(contract-call? .reputation-score initialize-user u1000000)
```

### Rate Another User
```clarity
(contract-call? .reputation-score rate-user 'SP1ABC... "dao" u85)
```

### Check Your Profile
```clarity
(contract-call? .reputation-score get-user-profile tx-sender)
```

### Claim Rewards
```clarity
(contract-call? .reputation-score claim-rewards)
```

## 📊 Reputation Categories

| Category | Weight | Description |
|----------|--------|-------------|
| 🏛️ **DAO** | 25% | Governance participation, proposal quality |
| 💎 **DeFi** | 30% | Protocol interactions, liquidity provision |
| 🛒 **Marketplace** | 25% | Trading behavior, dispute resolution |
| 🗳️ **Governance** | 20% | Voting patterns, community engagement |

## 🏅 Reputation Levels

- **Level 1** 🥉 Newcomer: Starting reputation
- **Level 2** 🥈 Contributor: 50+ score, 5+ ratings  
- **Level 3** 🥇 Trusted: 60+ score, 15+ ratings
- **Level 4** 💎 Expert: 70+ score, 30+ ratings
- **Level 5** 👑 Legend: 80+ score, 50+ ratings

## 💰 Staking & Rewards

### Minimum Stake
- **1 STX** minimum to participate
- Stake is used when rating others (10% per rating)
- Add more stake anytime to continue rating

### Reward Calculation
```
Base Reward = Total Score × 10
Level Bonus = Reputation Level × 100  
Verification Bonus = 500 STX (if verified)
```

## 🔧 Admin Functions

### Verify User
```clarity
(contract-call? .reputation-score verify-user 'SP1ABC...)
```

### Set Category Weights
```clarity
(contract-call? .reputation-score set-category-weight "dao" u30)
```

### Authorize Special Raters
```clarity
(contract-call? .reputation-score authorize-rater 'SP1ABC...)
```

## 📖 Usage Examples

### For DAOs
Rate members based on proposal quality, voting participation, and community contributions.

### For DeFi Protocols  
Track user behavior in lending, trading, and liquidity provision activities.

### For Marketplaces
Build trust between buyers and sellers through transaction-based reputation.

## 🛡️ Security Features

- ❌ **No Self-Rating**: Users cannot rate themselves
- 💸 **Stake Requirements**: Must stake STX to participate  
- 🔄 **One Rating Per Category**: Prevents spam ratings
- 👑 **Admin Controls**: Contract owner manages verification and weights

## 🔍 Read-Only Functions

- `get-user-profile`: View complete user reputation data
- `get-category-score`: Check score in specific category
- `get-rating`: View specific rating details
- `get-total-users`: Total platform users
- `get-reward-pool`:
