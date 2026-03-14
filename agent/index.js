const { ethers } = require('ethers');
const OpenAI = require('openai');

/**
 * AI Governance Agent
 * DAO 治理代理
 */
class GovernanceAgent {
    constructor(config) {
        this.id = config.id;
        this.name = config.name;
        this.dao = config.dao;
        this.strategy = config.strategy;
        this.registry = config.registry;
        this.autoVote = config.autoVote || false;
        
        this.provider = new ethers.JsonRpcProvider(config.rpcUrl);
        this.wallet = new ethers.Wallet(config.privateKey, this.provider);
        
        this.openai = new OpenAI({
            apiKey: config.openaiKey
        });
        
        this.running = false;
        this.interval = config.interval || 300000; // 5 分钟
        this.processedProposals = new Set();
    }

    /**
     * 启动 Agent
     */
    async start() {
        console.log(`🗳️ Governance Agent ${this.name} starting...`);
        this.running = true;
        
        while (this.running) {
            try {
                await this.runCycle();
            } catch (error) {
                console.error(`❌ Error: ${error.message}`);
            }
            
            await this.sleep(this.interval);
        }
    }

    /**
     * 停止 Agent
     */
    stop() {
        console.log(`🛑 Agent ${this.name} stopping...`);
        this.running = false;
    }

    /**
     * 单次运行周期
     */
    async runCycle() {
        // 1. 扫描新提案
        const proposals = await this.scanProposals();
        console.log(`📋 Found ${proposals.length} active proposals`);
        
        for (const proposal of proposals) {
            if (this.processedProposals.has(proposal.id)) {
                continue;
            }
            
            // 2. 分析提案
            const analysis = await this.analyzeProposal(proposal);
            console.log(`📊 Proposal ${proposal.id}: ${analysis.recommendation} (${analysis.confidence}%)`);
            
            // 3. 决策
            const decision = this.makeDecision(analysis);
            console.log(`🧠 Decision: ${decision.action}`);
            
            // 4. 执行投票
            if (this.autoVote && decision.action !== 'skip') {
                await this.executeVote(proposal.id, decision);
            }
            
            // 5. 通知
            await this.notifyDelegators(proposal, analysis, decision);
            
            this.processedProposals.add(proposal.id);
        }
    }

    /**
     * 扫描提案
     */
    async scanProposals() {
        // 模拟从 Snapshot/Tally 获取提案
        // 实际应调用 Snapshot API
        const proposals = [
            {
                id: '1',
                title: 'Increase Protocol Revenue Share',
                body: 'Proposal to increase the percentage of protocol revenue distributed to token holders from 10% to 15%.',
                start: Date.now() - 86400,
                end: Date.now() + 86400 * 3,
                author: '0x...'
            },
            {
                id: '2',
                title: 'Add New Collateral Type',
                body: 'Proposal to add WBTC as a supported collateral type with 70% LTV ratio.',
                start: Date.now() - 86400,
                end: Date.now() + 86400 * 3,
                author: '0x...'
            }
        ];
        
        return proposals.filter(p => !this.processedProposals.has(p.id));
    }

    /**
     * AI 分析提案
     */
    async analyzeProposal(proposal) {
        const prompt = `
Analyze this DAO governance proposal for ${this.dao}:

Title: ${proposal.title}
Description: ${proposal.body}

Agent Strategy: ${this.strategy}

Provide a comprehensive analysis as JSON:
{
    "recommendation": "FOR" | "AGAINST" | "ABSTAIN",
    "confidence": 0-100,
    "risks": ["list of potential risks"],
    "benefits": ["list of potential benefits"],
    "alignment": "how well it aligns with strategy",
    "reasoning": "detailed explanation of recommendation"
}
`;

        const response = await this.openai.chat.completions.create({
            model: "gpt-4",
            messages: [
                {
                    role: "system",
                    content: "You are an expert DAO governance analyst. Provide objective, thorough analysis."
                },
                {
                    role: "user",
                    content: prompt
                }
            ],
            temperature: 0.5
        });

        const analysis = JSON.parse(response.choices[0].message.content);
        
        return {
            ...analysis,
            proposalId: proposal.id,
            timestamp: Date.now()
        };
    }

    /**
     * 投票决策
     */
    makeDecision(analysis) {
        // 置信度检查
        if (analysis.confidence < 60) {
            return {
                action: 'abstain',
                support: 2, // ABSTAIN
                reason: 'Low confidence in analysis'
            };
        }
        
        // 高风险检查
        const highRisks = analysis.risks.filter(r => 
            r.toLowerCase().includes('critical') || 
            r.toLowerCase().includes('severe')
        );
        
        if (highRisks.length > 0 && analysis.recommendation === 'FOR') {
            return {
                action: 'against',
                support: 0, // AGAINST
                reason: `High risk detected: ${highRisks[0]}`
            };
        }
        
        // 根据推荐投票
        const supportMap = {
            'FOR': 1,
            'AGAINST': 0,
            'ABSTAIN': 2
        };
        
        return {
            action: analysis.recommendation.toLowerCase(),
            support: supportMap[analysis.recommendation],
            reason: analysis.reasoning
        };
    }

    /**
     * 执行投票
     */
    async executeVote(proposalId, decision) {
        console.log(`🗳️ Voting ${decision.action} on proposal ${proposalId}`);
        
        // 调用合约执行投票
        // const tx = await this.registry.executeVote(
        //     this.id,
        //     proposalId,
        //     decision.support,
        //     "0x"
        // );
        
        // console.log(`✅ Vote executed: ${tx.hash}`);
        
        return {
            proposalId,
            action: decision.action,
            timestamp: Date.now()
        };
    }

    /**
     * 通知委托人
     */
    async notifyDelegators(proposal, analysis, decision) {
        const notification = {
            agentId: this.id,
            agentName: this.name,
            proposal: {
                id: proposal.id,
                title: proposal.title
            },
            analysis: {
                recommendation: analysis.recommendation,
                confidence: analysis.confidence,
                risks: analysis.risks,
                benefits: analysis.benefits
            },
            decision: {
                action: decision.action,
                reason: decision.reason
            },
            timestamp: Date.now()
        };
        
        console.log(`📢 Notification sent to delegators`);
        
        // 实际应发送到通知服务（Telegram/Discord/Email）
        return notification;
    }

    /**
     * 辅助函数
     */
    sleep(ms) {
        return new Promise(resolve => setTimeout(resolve, ms));
    }
}

// 启动脚本
async function main() {
    const agent = new GovernanceAgent({
        id: 1,
        name: "Governance Alpha",
        dao: "Uniswap DAO",
        strategy: "支持增加协议收入的提案，反对高风险变更，关注安全性",
        rpcUrl: process.env.RPC_URL,
        privateKey: process.env.PRIVATE_KEY,
        openaiKey: process.env.OPENAI_KEY,
        registryAddress: process.env.REGISTRY_ADDRESS,
        autoVote: true,
        interval: 300000
    });

    await agent.start();
}

if (require.main === module) {
    main().catch(console.error);
}

module.exports = { GovernanceAgent };
