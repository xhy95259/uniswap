const { ethers } = require("hardhat");

/**
 * 部署测试代币的脚本
 * 这个脚本将部署两个测试用的ERC20代币，用于在Uniswap协议中进行测试
 */
module.exports = async ({ getNamedAccounts, deployments }) => {
    // 获取部署函数和部署者账户
    const { deploy } = deployments;
    const { deployer } = await getNamedAccounts();

    console.log("开始部署测试代币...");
    console.log("部署者地址:", deployer);

    // 部署第一个测试代币 (Token A)
    console.log("\n=== 部署 Token A ===");
    const tokenA = await deploy("TokenA", {
        // 使用TestToken合约
        contract: "TestToken", 
        // 从deployer账户部署
        from: deployer,
        // 构造函数参数：名称、符号、初始供应量(1000万个代币)
        args: ["Token A", "TKNA", ethers.parseEther("10000000")],
        // 记录部署日志
        log: true,
        // 如果合约已部署则跳过
        skipIfAlreadyDeployed: true,
    });
    console.log("Token A 部署地址:", tokenA.address);

    // 部署第二个测试代币 (Token B)
    console.log("\n=== 部署 Token B ===");
    const tokenB = await deploy("TokenB", {
        // 使用TestToken合约
        contract: "TestToken",
        // 从deployer账户部署
        from: deployer,
        // 构造函数参数：名称、符号、初始供应量(1000万个代币)
        args: ["Token B", "TKNB", ethers.parseEther("10000000")],
        // 记录部署日志
        log: true,
        // 如果合约已部署则跳过
        skipIfAlreadyDeployed: true,
    });
    console.log("Token B 部署地址:", tokenB.address);

    // 获取部署后的合约实例
    const tokenAContract = await ethers.getContractAt("TestToken", tokenA.address);
    const tokenBContract = await ethers.getContractAt("TestToken", tokenB.address);

    // 检查部署者的代币余额
    const balanceA = await tokenAContract.balanceOf(deployer);
    const balanceB = await tokenBContract.balanceOf(deployer);

    console.log("\n=== 部署完成 ===");
    console.log("部署者 Token A 余额:", ethers.formatEther(balanceA));
    console.log("部署者 Token B 余额:", ethers.formatEther(balanceB));

    // 智能合约验证 (仅在支持的网络上执行)
    const networkName = hre.network.name;
    const supportedNetworks = ["sepolia", "goerli", "mainnet", "polygon", "arbitrum"];
    
    if (supportedNetworks.includes(networkName)) {
        console.log(`\n📋 在 ${networkName} 网络上验证合约...`);
        
        if (tokenA.newlyDeployed) {
            console.log("正在验证 Token A 合约...");
            try {
                await hre.run("verify:verify", {
                    address: tokenA.address,
                    constructorArguments: ["Token A", "TKNA", ethers.parseEther("10000000")],
                });
                console.log("✅ Token A 合约验证成功");
            } catch (error) {
                console.log("❌ Token A 合约验证失败:", error.message);
            }
        }

        if (tokenB.newlyDeployed) {
            console.log("正在验证 Token B 合约...");
            try {
                await hre.run("verify:verify", {
                    address: tokenB.address,
                    constructorArguments: ["Token B", "TKNB", ethers.parseEther("10000000")],
                });
                console.log("✅ Token B 合约验证成功");
            } catch (error) {
                console.log("❌ Token B 合约验证失败:", error.message);
            }
        }
    } else {
        console.log(`\n📝 在 ${networkName} 网络上跳过合约验证 (本地开发网络)`);
        console.log("💡 提示: 要验证合约，请部署到测试网或主网");
        console.log("   例如: npx hardhat deploy --network sepolia");
    }

    // 返回部署的合约地址，供其他部署脚本使用
    return {
        tokenA: tokenA.address,
        tokenB: tokenB.address
    };
};

// 设置部署脚本的标签，用于选择性部署
module.exports.tags = ["tokens"];
// 设置依赖关系，这个脚本不依赖其他脚本
module.exports.dependencies = []; 