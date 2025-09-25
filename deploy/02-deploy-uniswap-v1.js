const { ethers } = require("hardhat");

/**
 * 部署Uniswap V1协议的脚本
 * 这个脚本将部署Uniswap V1的工厂合约和交易所合约
 * Uniswap V1的特点：
 * - 每个ERC20代币都与ETH配对
 * - 使用恒定乘积公式 (x * y = k)
 * - 每个交易对都是独立的合约
 */
module.exports = async ({ getNamedAccounts, deployments }) => {
    // 获取部署函数和部署者账户
    const { deploy, get } = deployments;
    const { deployer } = await getNamedAccounts();

    console.log("\n===============================");
    console.log("开始部署 Uniswap V1 协议...");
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

    // 步骤1: 部署Uniswap V1工厂合约
    console.log("\n=== 步骤1: 部署 Uniswap V1 Factory ===");
    const uniswapV1Factory = await deploy("UniswapV1Factory", {
        // 使用UniswapV1Factory合约
        contract: "UniswapV1Factory",
        // 从deployer账户部署
        from: deployer,
        // 工厂合约不需要构造函数参数
        args: [],
        // 记录部署日志
        log: true,
        // 如果合约已部署则跳过
        skipIfAlreadyDeployed: true,
    });
    console.log("Uniswap V1 Factory 部署地址:", uniswapV1Factory.address);

    // 获取工厂合约实例
    const factoryContract = await ethers.getContractAt("UniswapV1Factory", uniswapV1Factory.address);

    // 步骤2: 为Token A创建交易所
    console.log("\n=== 步骤2: 为 Token A 创建交易所 ===");
    
    // 检查Token A是否已有交易所
    let exchangeA = await factoryContract.getExchange(tokenA.address);
    if (exchangeA === ethers.ZeroAddress) {
        console.log("Token A 还没有交易所，正在创建...");
        
        // 创建Token A的交易所
        const createExchangeTxA = await factoryContract.createExchange(tokenA.address);
        console.log("创建交易所交易哈希:", createExchangeTxA.hash);
        
        // 等待交易确认
        await createExchangeTxA.wait();
        
        // 获取新创建的交易所地址
        exchangeA = await factoryContract.getExchange(tokenA.address);
        console.log("Token A 交易所创建成功，地址:", exchangeA);
    } else {
        console.log("Token A 交易所已存在，地址:", exchangeA);
    }

    // 步骤3: 为Token B创建交易所
    console.log("\n=== 步骤3: 为 Token B 创建交易所 ===");
    
    // 检查Token B是否已有交易所
    let exchangeB = await factoryContract.getExchange(tokenB.address);
    if (exchangeB === ethers.ZeroAddress) {
        console.log("Token B 还没有交易所，正在创建...");
        
        // 创建Token B的交易所
        const createExchangeTxB = await factoryContract.createExchange(tokenB.address);
        console.log("创建交易所交易哈希:", createExchangeTxB.hash);
        
        // 等待交易确认
        await createExchangeTxB.wait();
        
        // 获取新创建的交易所地址
        exchangeB = await factoryContract.getExchange(tokenB.address);
        console.log("Token B 交易所创建成功，地址:", exchangeB);
    } else {
        console.log("Token B 交易所已存在，地址:", exchangeB);
    }

    // 步骤4: 验证部署结果
    console.log("\n=== 步骤4: 验证部署结果 ===");
    
    // 获取交易所合约实例
    const exchangeAContract = await ethers.getContractAt("UniswapV1Exchange", exchangeA);
    const exchangeBContract = await ethers.getContractAt("UniswapV1Exchange", exchangeB);
    
    // 验证交易所配置
    const tokenAFromExchange = await exchangeAContract.token();
    const tokenBFromExchange = await exchangeBContract.token();
    const factoryFromExchangeA = await exchangeAContract.factory();
    const factoryFromExchangeB = await exchangeBContract.factory();
    
    console.log("验证结果:");
    console.log("- Exchange A 关联的代币:", tokenAFromExchange, "(应该等于", tokenA.address, ")");
    console.log("- Exchange B 关联的代币:", tokenBFromExchange, "(应该等于", tokenB.address, ")");
    console.log("- Exchange A 关联的工厂:", factoryFromExchangeA, "(应该等于", uniswapV1Factory.address, ")");
    console.log("- Exchange B 关联的工厂:", factoryFromExchangeB, "(应该等于", uniswapV1Factory.address, ")");
    
    // 验证是否正确
    const isValidA = tokenAFromExchange === tokenA.address && factoryFromExchangeA === uniswapV1Factory.address;
    const isValidB = tokenBFromExchange === tokenB.address && factoryFromExchangeB === uniswapV1Factory.address;
    
    if (isValidA && isValidB) {
        console.log("✅ Uniswap V1 部署验证成功！");
    } else {
        console.log("❌ Uniswap V1 部署验证失败！");
    }

    // 获取工厂统计信息
    const exchangeCount = await factoryContract.exchangeCount();
    console.log("\n=== Uniswap V1 部署统计 ===");
    console.log("总交易所数量:", exchangeCount.toString());
    
    // 智能合约验证 (仅在支持的网络上执行)
    const networkName = hre.network.name;
    const supportedNetworks = ["sepolia", "goerli", "mainnet", "polygon", "arbitrum"];
    
    if (supportedNetworks.includes(networkName) && uniswapV1Factory.newlyDeployed) {
        console.log(`\n📋 在 ${networkName} 网络上验证 Uniswap V1 Factory 合约...`);
        try {
            await hre.run("verify:verify", {
                address: uniswapV1Factory.address,
                constructorArguments: [],
            });
            console.log("✅ Uniswap V1 Factory 合约验证成功");
        } catch (error) {
            console.log("❌ Uniswap V1 Factory 合约验证失败:", error.message);
        }
    } else if (!supportedNetworks.includes(networkName)) {
        console.log(`\n📝 在 ${networkName} 网络上跳过合约验证 (本地开发网络)`);
    }

    console.log("\n===============================");
    console.log("Uniswap V1 部署完成！");
    console.log("===============================");

    // 返回部署的合约地址
    return {
        factory: uniswapV1Factory.address,
        exchangeA: exchangeA,
        exchangeB: exchangeB
    };
};

// 设置部署脚本的标签
module.exports.tags = ["uniswap-v1"];
// 设置依赖关系，需要先部署代币
module.exports.dependencies = ["tokens"]; 