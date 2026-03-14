# Agent Governance

> 🗳️ AI DAO 治理代理

**Autonomous AI-Powered Governance Agent for DAOs**

## 为什么需要 Agent Governance？

- DAO 提案数量激增
- 投票参与率低
- 提案分析耗时
- 委托投票不透明
- 治理效率低下

## 功能特性

- ✅ **AI 提案分析** - 自动总结提案内容
- ✅ **智能投票建议** - 基于策略推荐投票
- ✅ **自动投票** - 代表委托人投票
- ✅ **治理参与记录** - 追踪投票历史
- ✅ **收益分配** - 治理激励自动分发
- ✅ **风险预警** - 提案风险检测

## 快速开始

### 部署合约

```bash
npm install
npm run compile
npm run deploy
```

### 配置 Agent

```javascript
const agent = new GovernanceAgent({
    dao: "Uniswap DAO",
    strategy: "支持增加协议收入的提案，反对高风险变更",
    autoVote: true,
    delegateThreshold: 1000 // 最小委托代币
});
```

### 启动 Agent

```bash
npm run agent
```

## 架构

```
┌──────────────────────────────────────────────────┐
│              Governance Agent                    │
│  ┌──────────┐  ┌──────────┐  ┌──────────┐       │
│  │ 提案监控  │  │ AI 分析  │  │ 投票决策  │       │
│  │ (Scan)   │  │ (Analyze)│  │ (Vote)   │       │
│  └──────────┘  └──────────┘  └──────────┘       │
└────────────────────┬─────────────────────────────┘
                     │
                     ▼
┌──────────────────────────────────────────────────┐
│         Governance Registry (合约)               │
│  ┌──────────┐  ┌──────────┐  ┌──────────┐       │
│  │ 委托管理  │  │ 投票记录  │  │ 收益分配  │       │
│  └──────────┘  └──────────┘  └──────────┘       │
└────────────────────┬─────────────────────────────┘
                     │
         ┌───────────┼───────────┐
         ▼           ▼           ▼
    ┌─────────┐ ┌─────────┐ ┌─────────┐
    │Snapshot │ │ Tally   │ │  DAO    │
    │         │ │         │ │Governor │
    └─────────┘ └─────────┘ └─────────┘
```

## 合约架构

```
contracts/
├── GovernanceRegistry.sol  # Agent 注册
├── DelegationManager.sol   # 委托管理
├── VoteExecutor.sol        # 投票执行
└── RewardDistributor.sol   # 奖励分发
```

## 核心功能

### 1. 注册 Agent

```solidity
function registerAgent(
    string calldata _name,
    string calldata _strategy,
    address _votingContract
) external returns (uint256 agentId) {
    agentId = ++agentCounter;
    
    agents[agentId] = Agent({
        id: agentId,
        name: _name,
        owner: msg.sender,
        strategy: _strategy,
        votingContract: _votingContract,
        totalDelegated: 0,
        totalVotes: 0,
        active: true
    });
    
    emit AgentRegistered(agentId, _name, msg.sender);
}
```

### 2. 委托投票权

```solidity
function delegate(
    uint256 _agentId,
    uint256 _amount
) external {
    Agent storage agent = agents[_agentId];
    require(agent.active, "Agent not active");
    
    // 转移投票权
    IERC20(governanceToken).transferFrom(msg.sender, address(this), _amount);
    
    delegations[_agentId][msg.sender] += _amount;
    agent.totalDelegated += _amount;
    
    emit Delegated(_agentId, msg.sender, _amount);
}
```

### 3. AI 分析提案

```solidity
function analyzeProposal(
    uint256 _proposalId,
    string calldata _proposalContent
) external onlyAgent returns (VoteRecommendation memory) {
    // 调用 AI 分析（链下）
    // 实际实现通过 oracle 或 agent
    
    VoteRecommendation memory rec = VoteRecommendation({
        proposalId: _proposalId,
        recommendation: VoteType.YES, // AI 决策
        confidence: 85, // 置信度
        reasoning: "Proposal increases protocol revenue with low risk",
        timestamp: block.timestamp
    });
    
    emit ProposalAnalyzed(_proposalId, rec.recommendation, rec.confidence);
    
    return rec;
}
```

### 4. 执行投票

```solidity
function executeVote(
    uint256 _agentId,
    uint256 _proposalId,
    uint8 _support,
    bytes calldata _signature
) external onlyAgent {
    Agent storage agent = agents[_agentId];
    
    // 验证签名
    require(verifySignature(_agentId, _proposalId, _signature), "Invalid signature");
    
    // 调用 DAO 投票合约
    IGovernor(agent.votingContract).castVote(_proposalId, _support);
    
    agent.totalVotes++;
    
    emit VoteExecuted(_agentId, _proposalId, _support);
}
```

## Agent 实现

### 提案监控

```javascript
class ProposalMonitor {
    async scan(dao) {
        // 从 Snapshot/Tally 获取新提案
        const proposals = await this.snapshot.getActiveProposals(dao);
        
        for (const proposal of proposals) {
            if (!this.processed.has(proposal.id)) {
                await this.analyzeAndVote(proposal);
                this.processed.add(proposal.id);
            }
        }
    }
}
```

### AI 分析

```javascript
class ProposalAnalyzer {
    async analyze(proposal, agentStrategy) {
        const prompt = `
Analyze this DAO governance proposal:

Title: ${proposal.title}
Description: ${proposal.body}

Agent Strategy: ${agentStrategy}

Provide analysis as JSON:
{
    "recommendation": "FOR" | "AGAINST" | "ABSTAIN",
    "confidence": 0-100,
    "risks": ["risk1", "risk2"],
    "benefits": ["benefit1", "benefit2"],
    "reasoning": "explanation"
}
`;

        const response = await this.openai.chat.completions.create({
            model: "gpt-4",
            messages: [
                { role: "system", content: "You are a DAO governance analyst." },
                { role: "user", content: prompt }
            ]
        });

        return JSON.parse(response.choices[0].message.content);
    }
}
```

### 投票决策

```javascript
class VoteDecider {
    decide(analysis, strategy) {
        // 置信度检查
        if (analysis.confidence < 70) {
            return { action: 'abstain', reason: 'Low confidence' };
        }
        
        // 风险检查
        if (analysis.risks.some(r => this.isHighRisk(r, strategy))) {
            return { action: 'against', reason: 'High risk detected' };
        }
        
        // 策略匹配
        if (this.matchesStrategy(analysis, strategy)) {
            return { action: 'for', reason: analysis.reasoning };
        }
        
        return { action: 'abstain', reason: 'Strategy mismatch' };
    }
}
```

## Agent 主循环

```javascript
class GovernanceAgent {
    async start() {
        while (this.running) {
            // 1. 扫描新提案
            const proposals = await this.monitor.scan(this.dao);
            
            for (const proposal of proposals) {
                // 2. AI 分析
                const analysis = await this.analyzer.analyze(proposal, this.strategy);
                
                // 3. 决策
                const decision = this.decider.decide(analysis, this.strategy);
                
                // 4. 执行投票
                if (this.autoVote) {
                    await this.executeVote(proposal.id, decision);
                }
                
                // 5. 通知委托人
                await this.notifyDelegators(proposal, decision);
            }
            
            await sleep(this.interval);
        }
    }
}
```

## 收益分配

```solidity
function distributeRewards(uint256 _agentId) external {
    Agent storage agent = agents[_agentId];
    
    uint256 totalReward = calculateReward(_agentId);
    
    for (address delegator in delegations[_agentId]) {
        uint256 share = (delegations[_agentId][delegator] * totalReward) / agent.totalDelegated;
        rewards[delegator] += share;
    }
    
    emit RewardsDistributed(_agentId, totalReward);
}
```

## 前端功能

- 🤖 Agent 管理
- 📋 提案分析
- 🗳️ 投票记录
- 💰 委托管理
- 📊 收益追踪
- 🔔 治理通知

## 技术栈

- **合约**: Solidity + Hardhat
- **Agent**: Node.js + OpenAI
- **治理**: Snapshot + Tally
- **前端**: Next.js + wagmi

## 黑客松信息

- **赛道**: AI + DAO Tools
- **创新点**: AI 分析 + 自动投票 + 委托激励
- **演示**: 委托 → 提案 → AI 分析 → 自动投票

## 安全机制

- ✅ 策略透明
- ✅ 签名验证
- ✅ 委托上限
- ✅ 紧急撤销
- ✅ 审计

## License

MIT
