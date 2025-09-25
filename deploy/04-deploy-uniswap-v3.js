const { ethers } = require("hardhat");

/**
 * Uniswap V3 协议部署脚本
 * 
 * 部署内容：
 * 1. TestV3Callbacks 回调测试合约
 * 2. 多个费率层级的 UniswapV3Pool 合约
 * 3. 池子初始化和基本配置
 * 4. 合约验证（测试网/主网）
 */
module.exports = async ({ getNamedAccounts, deployments, getChainId, network }) => {
    const { deploy, get } = deployments;
    const { deployer } = await getNamedAccounts();
    
    console.log("\n===============================");
    console.log("开始部署 Uniswap V3 协议...");
    console.log("===============================");
    console.log("部署者地址:", deployer);
    
    // V3 协议常量
    const FEE_TIERS = {
        LOW: 500,      // 0.05%
        MEDIUM: 3000,  // 0.3%
        HIGH: 10000    // 1%
    };
    
    const TICK_SPACINGS = {
        LOW: 10,
        MEDIUM: 60,
        HIGH: 200
    };
    
    const PRICE_1_1 = "79228162514264337593543950336"; // 1:1 价格对应的 sqrtPriceX96
    
    try {
        // 获取已部署的代币合约
        const tokenA = await get("TokenA");
        const tokenB = await get("TokenB");
        
        console.log("使用已部署的测试代币:");
        console.log("Token A 地址:", tokenA.address);
        console.log("Token B 地址:", tokenB.address);
        
        // 确保代币地址排序 (token0 < token1)
        const token0Address = tokenA.address.toLowerCase() < tokenB.address.toLowerCase() ? tokenA.address : tokenB.address;
        const token1Address = tokenA.address.toLowerCase() < tokenB.address.toLowerCase() ? tokenB.address : tokenA.address;
        const token0Name = tokenA.address.toLowerCase() < tokenB.address.toLowerCase() ? "Token A" : "Token B";
        const token1Name = tokenA.address.toLowerCase() < tokenB.address.toLowerCase() ? "Token B" : "Token A";
        
        console.log("\n=== 代币地址排序 ===");
        console.log(`Token0 (${token0Name}):`, token0Address);
        console.log(`Token1 (${token1Name}):`, token1Address);
        
        // === 步骤1: 部署 TestV3Callbacks 回调合约 ===
        console.log("\n=== 步骤1: 部署 V3 回调测试合约 ===");
        const testV3Callbacks = await deploy("TestV3Callbacks", {
            from: deployer,
            log: true,
            waitConfirmations: network.live ? 5 : 1,
        });
        
        if (testV3Callbacks.newlyDeployed) {
            console.log("TestV3Callbacks 合约部署地址:", testV3Callbacks.address);
            
            // 给回调合约转一些代币用于测试
            const tokenAContract = await ethers.getContractAt("TestToken", tokenA.address);
            const tokenBContract = await ethers.getContractAt("TestToken", tokenB.address);
            
            const fundAmount = ethers.parseEther("100000"); // 10万个代币
            
            console.log("正在给回调合约转账测试代币...");
            const tx1 = await tokenAContract.transfer(testV3Callbacks.address, fundAmount);
            await tx1.wait();
            const tx2 = await tokenBContract.transfer(testV3Callbacks.address, fundAmount);
            await tx2.wait();
            
            console.log("✅ 回调合约代币转账完成");
        }
        
        // === 步骤2: 部署不同费率的 V3 Pool 合约 ===
        console.log("\n=== 步骤2: 部署 Uniswap V3 流动性池 ===");
        
        const deployedPools = {};
        
        // 部署低费率池 (0.05%)
        console.log("\n--- 部署低费率池 (0.05%) ---");
        const poolLow = await deploy("UniswapV3Pool_Low", {
            contract: "UniswapV3Pool",
            from: deployer,
            args: [
                deployer, // factory 地址 (使用 deployer 作为工厂)
                token0Address,
                token1Address,
                FEE_TIERS.LOW,
                TICK_SPACINGS.LOW
            ],
            log: true,
            waitConfirmations: network.live ? 5 : 1,
        });
        deployedPools.low = poolLow;
        console.log("低费率池部署地址:", poolLow.address);
        
        // 部署中等费率池 (0.3%) - 主要池子
        console.log("\n--- 部署中等费率池 (0.3%) - 主要池子 ---");
        const poolMedium = await deploy("UniswapV3Pool_Medium", {
            contract: "UniswapV3Pool",
            from: deployer,
            args: [
                deployer, // factory 地址
                token0Address,
                token1Address,
                FEE_TIERS.MEDIUM,
                TICK_SPACINGS.MEDIUM
            ],
            log: true,
            waitConfirmations: network.live ? 5 : 1,
        });
        deployedPools.medium = poolMedium;
        console.log("中等费率池部署地址:", poolMedium.address);
        
        // 部署高费率池 (1%)
        console.log("\n--- 部署高费率池 (1%) ---");
        const poolHigh = await deploy("UniswapV3Pool_High", {
            contract: "UniswapV3Pool",
            from: deployer,
            args: [
                deployer, // factory 地址
                token0Address,
                token1Address,
                FEE_TIERS.HIGH,
                TICK_SPACINGS.HIGH
            ],
            log: true,
            waitConfirmations: network.live ? 5 : 1,
        });
        deployedPools.high = poolHigh;
        console.log("高费率池部署地址:", poolHigh.address);
        
        // === 步骤3: 初始化流动性池 ===
        console.log("\n=== 步骤3: 初始化流动性池 ===");
        
        for (const [tier, poolDeployment] of Object.entries(deployedPools)) {
            if (poolDeployment.newlyDeployed) {
                console.log(`\n--- 初始化 ${tier} 费率池 ---`);
                
                const poolContract = await ethers.getContractAt("UniswapV3Pool", poolDeployment.address);
                
                try {
                    // 检查池子是否已初始化
                    const slot0 = await poolContract.slot0();
                    
                    if (slot0.sqrtPriceX96 === 0n) {
                        console.log("池子未初始化，正在初始化...");
                        const initTx = await poolContract.initialize(PRICE_1_1);
                        const receipt = await initTx.wait();
                        console.log(`✅ ${tier} 费率池初始化成功，Gas Used: ${receipt.gasUsed.toString()}`);
                    } else {
                        console.log(`✅ ${tier} 费率池已初始化，跳过`);
                    }
                    
                    // 设置回调合约
                    console.log("设置回调合约...");
                    const setCallbackTx = await poolContract.setCallback(testV3Callbacks.address);
                    await setCallbackTx.wait();
                    console.log(`✅ ${tier} 费率池回调合约设置完成`);
                    
                } catch (error) {
                    console.log(`⚠️ ${tier} 费率池初始化失败:`, error.message);
                }
            }
        }
        
        // === 步骤4: 验证部署结果 ===
        console.log("\n=== 步骤4: 验证部署结果 ===");
        
        console.log("验证结果:");
        
        for (const [tier, poolDeployment] of Object.entries(deployedPools)) {
            const poolContract = await ethers.getContractAt("UniswapV3Pool", poolDeployment.address);
            
            try {
                const factory = await poolContract.factory();
                const token0 = await poolContract.token0();
                const token1 = await poolContract.token1();
                const fee = await poolContract.fee();
                const tickSpacing = await poolContract.tickSpacing();
                const slot0 = await poolContract.slot0();
                const callbackContract = await poolContract.callbackContract();
                
                console.log(`\n--- ${tier.toUpperCase()} 费率池验证 ---`);
                console.log("- 池子地址:", poolDeployment.address);
                console.log("- Factory:", factory, "(应该等于", deployer, ")");
                console.log("- Token0:", token0, "(应该等于", token0Address, ")");
                console.log("- Token1:", token1, "(应该等于", token1Address, ")");
                console.log("- 费率:", fee.toString(), "bps");
                console.log("- Tick间距:", tickSpacing.toString());
                console.log("- 当前价格:", slot0.sqrtPriceX96.toString());
                console.log("- 当前Tick:", slot0.tick.toString());
                console.log("- 回调合约:", callbackContract);
                console.log("- 解锁状态:", slot0.unlocked);
                
                // 验证配置正确性
                const expectedFee = tier === 'low' ? FEE_TIERS.LOW : tier === 'medium' ? FEE_TIERS.MEDIUM : FEE_TIERS.HIGH;
                const expectedTickSpacing = tier === 'low' ? TICK_SPACINGS.LOW : tier === 'medium' ? TICK_SPACINGS.MEDIUM : TICK_SPACINGS.HIGH;
                
                if (factory.toLowerCase() === deployer.toLowerCase() &&
                    token0.toLowerCase() === token0Address.toLowerCase() &&
                    token1.toLowerCase() === token1Address.toLowerCase() &&
                    fee.toString() === expectedFee.toString() &&
                    tickSpacing.toString() === expectedTickSpacing.toString() &&
                    callbackContract.toLowerCase() === testV3Callbacks.address.toLowerCase()) {
                    console.log(`✅ ${tier.toUpperCase()} 费率池验证成功！`);
                } else {
                    console.log(`❌ ${tier.toUpperCase()} 费率池验证失败！`);
                }
                
            } catch (error) {
                console.log(`❌ ${tier.toUpperCase()} 费率池验证出错:`, error.message);
            }
        }
        
        // === 步骤5: 显示部署统计 ===
        console.log("\n=== Uniswap V3 部署统计 ===");
        console.log("已部署的池子数量:", Object.keys(deployedPools).length);
        console.log("费率层级:");
        console.log("- 低费率 (0.05%):", deployedPools.low.address);
        console.log("- 中等费率 (0.3%):", deployedPools.medium.address);
        console.log("- 高费率 (1%):", deployedPools.high.address);
        console.log("回调测试合约:", testV3Callbacks.address);
        
        // 智能合约验证 (仅在支持的网络上执行)
        const networkName = network.name;
        const supportedNetworks = ["sepolia", "goerli", "mainnet", "polygon", "arbitrum"];
        
        if (supportedNetworks.includes(networkName)) {
            console.log(`\n📋 在 ${networkName} 网络上验证合约...`);
            
            // 验证回调合约
            if (testV3Callbacks.newlyDeployed) {
                console.log("正在验证 TestV3Callbacks 合约...");
                try {
                    await hre.run("verify:verify", {
                        address: testV3Callbacks.address,
                        constructorArguments: [],
                    });
                    console.log("✅ TestV3Callbacks 合约验证成功");
                } catch (error) {
                    console.log("❌ TestV3Callbacks 合约验证失败:", error.message);
                }
            }
            
            // 验证池子合约
            for (const [tier, poolDeployment] of Object.entries(deployedPools)) {
                if (poolDeployment.newlyDeployed) {
                    console.log(`正在验证 ${tier} 费率池合约...`);
                    try {
                        const expectedFee = tier === 'low' ? FEE_TIERS.LOW : tier === 'medium' ? FEE_TIERS.MEDIUM : FEE_TIERS.HIGH;
                        const expectedTickSpacing = tier === 'low' ? TICK_SPACINGS.LOW : tier === 'medium' ? TICK_SPACINGS.MEDIUM : TICK_SPACINGS.HIGH;
                        
                        await hre.run("verify:verify", {
                            address: poolDeployment.address,
                            constructorArguments: [
                                deployer,
                                token0Address,
                                token1Address,
                                expectedFee,
                                expectedTickSpacing
                            ],
                        });
                        console.log(`✅ ${tier} 费率池合约验证成功`);
                    } catch (error) {
                        console.log(`❌ ${tier} 费率池合约验证失败:`, error.message);
                    }
                }
            }
        } else {
            console.log(`\n📝 在 ${networkName} 网络上跳过合约验证 (本地开发网络)`);
        }
        
        console.log("\n===============================");
        console.log("Uniswap V3 部署完成！");
        console.log("===============================");
        console.log("关键信息汇总:");
        console.log("- 回调合约地址:", testV3Callbacks.address);
        console.log("- 低费率池 (0.05%):", deployedPools.low.address);
        console.log("- 中等费率池 (0.3%):", deployedPools.medium.address);
        console.log("- 高费率池 (1%):", deployedPools.high.address);
        console.log("- Token0 (排序后):", token0Address);
        console.log("- Token1 (排序后):", token1Address);
        
        // 返回部署的合约地址
        return {
            testV3Callbacks: testV3Callbacks.address,
            poolLow: deployedPools.low.address,
            poolMedium: deployedPools.medium.address,
            poolHigh: deployedPools.high.address,
            token0: token0Address,
            token1: token1Address
        };
        
    } catch (error) {
        console.error("❌ Uniswap V3 部署失败:", error);
        throw error;
    }
};

// 设置部署脚本的标签
module.exports.tags = ["uniswap-v3"];
// 设置依赖关系，需要先部署代币和 V1、V2
module.exports.dependencies = ["tokens", "uniswap-v1", "uniswap-v2"]; 