# 👩‍💼 Women-Entrepreneur Micro-grant Distribution 

A blockchain-based micro-grant distribution system that empowers women entrepreneurs through **group accountability** and **conditional fund release**.

## 🌟 Features

- 👥 **Group Formation**: Create and join accountability groups (max 5 members)
- 📈 **Progress Tracking**: Report milestones and track progress scores
- 💰 **Conditional Grants**: Claim funds based on milestone completion
- 🔒 **Smart Validation**: Automated milestone verification system
- 📊 **Transparent Reporting**: On-chain progress and claim history

## 🚀 How It Works

1. **Create a Group** 👑
   - Group leader sets grant amount and creates accountability group
   - Up to 5 women entrepreneurs can join each group

2. **Report Progress** 📝
   - Members regularly report milestone progress (0-100 score)
   - Completing milestones with 80+ score unlocks grant eligibility

3. **Claim Grants** 💎
   - Claim proportional grant funds after completing milestones
   - Cooldown period prevents frequent claims

4. **Group Validation** ✅
   - Group leaders validate overall group progress

## 💻 Usage Instructions

### Deploy Contract
```bash
clarinet deploy
```

### Create Accountability Group
```clarity
(contract-call? .Women-Entrepreneur-Micro-grant-Distribution create-group u1000000) ;; 1 STX grant pool
```

### Join Existing Group
```clarity
(contract-call? .Women-Entrepreneur-Micro-grant-Distribution join-group u1)
```

### Deposit Funds (Owner Only)
```clarity
(contract-call? .Women-Entrepreneur-Micro-grant-Distribution deposit-funds u5000000) ;; 5 STX
```

### Report Milestone Progress
```clarity
(contract-call? .Women-Entrepreneur-Micro-grant-Distribution report-milestone u1 u85) ;; 85% progress
```

### Claim Grant Funds
```clarity
(contract-call? .Women-Entrepreneur-Micro-grant-Distribution claim-grant u1)
```

## 📋 Read-Only Functions

- `get-group-info` - View group details
- `get-member-group` - Find member's group
- `get-member-progress` - Check progress history
- `get-claim-info` - View claim history
- `get-contract-balance` - Check contract funds
- `get-total-groups` - Count total groups

## 🏗️ Contract Structure

### Key Constants
- **MAX_GROUP_SIZE**: 5 members maximum
- **MILESTONE_BLOCKS**: 144 blocks cooldown between claims
- **Progress Threshold**: 80+ score required for milestone completion

### Error Codes
- `ERR_UNAUTHORIZED (100)` - Permission denied
- `ERR_INVALID_AMOUNT (101)` - Invalid amount specified  
- `ERR_INSUFFICIENT_FUNDS (102)` - Contract lacks funds
- `ERR_GROUP_NOT_FOUND (103)` - Group doesn't exist
- `ERR_ALREADY_MEMBER (104)` - Already in a group
- `ERR_NOT_GROUP_MEMBER (105)` - Not a group member
- `ERR_MILESTONE_NOT_MET (106)` - Milestone requirements not met
- `ERR_GRANT_ALREADY_CLAIMED (107)` - Recent claim exists
- `ERR_GROUP_FULL (108)` - Group at capacity

## 🧪 Testing

Run tests with Clarinet:
```bash
clarinet test
```

## 🔐 Security Features

- Role-based access control
- Milestone validation requirements
- Claim cooldown periods  
- Balance verification
- Group membership verification

## 🤝 Contributing

Contributions welcome! Focus on enhancing accountability mechanisms and user experience.

---

Built with 💜 for women entrepreneurs worldwide
