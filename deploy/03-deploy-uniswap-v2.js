const { ethers } = require("hardhat");

/**
 * 部署Uniswap V2协议的脚本
 * 这个脚本将部署Uniswap V2的工厂合约和交易对合约
 * Uniswap V2的改进：
 * - 支持任意ERC20代币之间的直接交易（不再需要ETH作为中介）
 * - 使用CREATE2确定性部署交易对
 * - 引入价格预言机功能
 * - 支持协议费用机制
 */
module.exports = async ({ getNamedAccounts, deployments }) => {
    // 获取部署函数和部署者账户
    const { deploy, get } = deployments;
    const { deployer } = await getNamedAccounts();

    console.log("\n===============================");
    console.log("开始部署 Uniswap V2 协议...");
    console.log("===============================");
    console.log("部署者地址:", deployer);

    // 获取之前部署的测试代币地址
    let tokenA, tokenB;
    try {
        tokenA = await get("TokenA");
        tokenB = await get("TokenB");
        console.log("使用已部署的测试代币:");
        console.log("Token A 地址:", tokenA.address);
        console.log("Token B 地址:", tokenB.address);
    } catch (error) {
        console.log("未找到已部署的测试代币，请先运行代币部署脚本");
        return;
    }

    // 步骤1: 部署Uniswap V2工厂合约
    console.log("\n=== 步骤1: 部署 Uniswap V2 Factory ===");
    const uniswapV2Factory = await deploy("UniswapV2Factory", {
        // 使用UniswapV2Factory合约
        contract: "UniswapV2Factory",
        // 从deployer账户部署
        from: deployer,
        // 构造函数参数：费用设置权限地址（设为部署者）
        args: [deployer],
        // 记录部署日志
        log: true,
        // 如果合约已部署则跳过
        skipIfAlreadyDeployed: true,
    });
    console.log("Uniswap V2 Factory 部署地址:", uniswapV2Factory.address);

    // 获取工厂合约实例
    const factoryContract = await ethers.getContractAt("UniswapV2Factory", uniswapV2Factory.address);

    // 步骤2: 创建Token A和Token B的交易对
    console.log("\n=== 步骤2: 创建 Token A/Token B 交易对 ===");
    
    // 检查交易对是否已存在
    let pairAddress = await factoryContract.getPair(tokenA.address, tokenB.address);
    
    if (pairAddress === ethers.ZeroAddress) {
        console.log("Token A/Token B 交易对还不存在，正在创建...");
        
        // 创建交易对
        const createPairTx = await factoryContract.createPair(tokenA.address, tokenB.address);
        console.log("创建交易对交易哈希:", createPairTx.hash);
        
        // 等待交易确认
        const receipt = await createPairTx.wait();
        console.log("交易确认，Gas Used:", receipt.gasUsed.toString());
        
        // 获取新创建的交易对地址
        pairAddress = await factoryContract.getPair(tokenA.address, tokenB.address);
        console.log("Token A/Token B 交易对创建成功，地址:", pairAddress);
        
        // 从事件日志中获取创建信息
        const pairCreatedEvent = receipt.events?.find(e => e.event === 'PairCreated');
        if (pairCreatedEvent) {
            console.log("事件详情:");
            console.log("- Token0:", pairCreatedEvent.args.token0);
            console.log("- Token1:", pairCreatedEvent.args.token1);
            console.log("- Pair Address:", pairCreatedEvent.args.pair);
            console.log("- Total Pairs:", pairCreatedEvent.args[3].toString());
        }
    } else {
        console.log("Token A/Token B 交易对已存在，地址:", pairAddress);
    }

    // 步骤3: 验证交易对配置
    console.log("\n=== 步骤3: 验证交易对配置 ===");
    
    // 获取交易对合约实例
    const pairContract = await ethers.getContractAt("UniswapV2Pair", pairAddress);
    
    // 验证交易对配置
    const token0 = await pairContract.token0();
    const token1 = await pairContract.token1();
    const factory = await pairContract.factory();
    const pairName = await pairContract.name();
    const pairSymbol = await pairContract.symbol();
    const pairDecimals = await pairContract.decimals();
    
    console.log("交易对信息:");
    console.log("- Token0:", token0);
    console.log("- Token1:", token1);
    console.log("- Factory:", factory);
    console.log("- Name:", pairName);
    console.log("- Symbol:", pairSymbol);
    console.log("- Decimals:", pairDecimals);
    
    // 验证token排序（Uniswap V2按地址排序）
    const sortedTokens = tokenA.address.toLowerCase() < tokenB.address.toLowerCase() 
        ? [tokenA.address, tokenB.address] 
        : [tokenB.address, tokenA.address];
    
    console.log("\n地址排序验证:");
    console.log("- 期望 Token0:", sortedTokens[0]);
    console.log("- 实际 Token0:", token0);
    console.log("- 期望 Token1:", sortedTokens[1]);
    console.log("- 实际 Token1:", token1);
    
    // 验证是否正确
    const isValidPair = token0 === sortedTokens[0] && 
                       token1 === sortedTokens[1] && 
                       factory === uniswapV2Factory.address;
    
    if (isValidPair) {
        console.log("✅ Uniswap V2 交易对验证成功！");
    } else {
        console.log("❌ Uniswap V2 交易对验证失败！");
    }

    // 步骤4: 检查工厂状态
    console.log("\n=== 步骤4: 检查工厂状态 ===");
    
    // 获取工厂统计信息
    const allPairsLength = await factoryContract.allPairsLength();
    const feeTo = await factoryContract.feeTo();
    const feeToSetter = await factoryContract.feeToSetter();
    
    console.log("工厂状态:");
    console.log("- 总交易对数量:", allPairsLength.toString());
    console.log("- 费用接收地址:", feeTo);
    console.log("- 费用设置权限地址:", feeToSetter);
    
    // 如果交易对数量大于0，显示所有交易对
    if (allPairsLength > 0n) {
        console.log("\n所有交易对:");
        for (let i = 0; i < Number(allPairsLength); i++) {
            const pairAddr = await factoryContract.allPairs(i);
            console.log(`- 交易对 ${i}: ${pairAddr}`);
        }
    }

    // 步骤5: 获取交易对储备量和流动性信息
    console.log("\n=== 步骤5: 检查交易对状态 ===");
    
    try {
        // 获取储备量
        const reserves = await pairContract.getReserves();
        const totalSupply = await pairContract.totalSupply();
        
        console.log("交易对状态:");
        console.log("- Reserve0:", ethers.formatEther(reserves._reserve0));
        console.log("- Reserve1:", ethers.formatEther(reserves._reserve1));
        console.log("- 最后更新时间:", new Date(Number(reserves._blockTimestampLast) * 1000).toLocaleString());
        console.log("- 流动性代币总供应量:", ethers.formatEther(totalSupply));
        
        // 检查是否已初始化
        if (reserves._reserve0 === 0n && reserves._reserve1 === 0n) {
            console.log("⚠️  交易对尚未添加流动性");
        } else {
            console.log("✅ 交易对已有流动性");
        }
    } catch (error) {
        console.log("获取交易对状态时出错:", error.message);
    }

    // 智能合约验证 (仅在支持的网络上执行)
    const networkName = hre.network.name;
    const supportedNetworks = ["sepolia", "goerli", "mainnet", "polygon", "arbitrum"];
    
    if (supportedNetworks.includes(networkName) && uniswapV2Factory.newlyDeployed) {
        console.log(`\n📋 在 ${networkName} 网络上验证 Uniswap V2 Factory 合约...`);
        try {
            await hre.run("verify:verify", {
                address: uniswapV2Factory.address,
                constructorArguments: [deployer],
            });
            console.log("✅ Uniswap V2 Factory 合约验证成功");
        } catch (error) {
            console.log("❌ Uniswap V2 Factory 合约验证失败:", error.message);
        }
    } else if (!supportedNetworks.includes(networkName)) {
        console.log(`\n📝 在 ${networkName} 网络上跳过合约验证 (本地开发网络)`);
    }

    console.log("\n===============================");
    console.log("Uniswap V2 部署完成！");
    console.log("===============================");
    console.log("关键信息汇总:");
    console.log("- Factory 地址:", uniswapV2Factory.address);
    console.log("- Token A/B 交易对地址:", pairAddress);
    console.log("- Token0 (sorted):", token0);
    console.log("- Token1 (sorted):", token1);

    // 返回部署的合约地址
    return {
        factory: uniswapV2Factory.address,
        pair: pairAddress,
        token0: token0,
        token1: token1
    };
};

// 设置部署脚本的标签
module.exports.tags = ["uniswap-v2"];
// 设置依赖关系，需要先部署代币
module.exports.dependencies = ["tokens"]; 