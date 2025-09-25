require("@nomicfoundation/hardhat-toolbox");
require("hardhat-deploy");
require("dotenv").config();

// 为 solidity-coverage 插件提供 ethers v6 兼容性
// 注意：不要在这里导入 hardhat，这会导致循环依赖
const compatUtils = {
  parseEther: function(value) {
    // 将字符串转换为 BigInt
    return BigInt(value) * BigInt(10) ** BigInt(18);
  },
  formatEther: function(value) {
    // 将 BigInt 转换为字符串
    return (BigInt(value) / BigInt(10) ** BigInt(18)).toString();
  },
  BigNumber: {
    from: function(value) {
      return BigInt(value);
    }
  }
};

// 添加兼容层到全局对象
global.ethersUtils = compatUtils;

/** @type import('hardhat/config').HardhatUserConfig */
module.exports = {
  // Solidity编译器配置
  solidity: {
    version: "0.8.28",
    settings: {
      optimizer: {
        enabled: true,
        runs: 200
      }
    }
  },

  // 网络配置
  networks: {
    hardhat: {
      chainId: 31337,
      allowUnlimitedContractSize: true
    },
    localhost: {
      chainId: 31337,
      allowUnlimitedContractSize: true
    },
    
    // 以太坊主网
    mainnet: {
      url: `https://mainnet.infura.io/v3/${process.env.INFURA_API_KEY}`,
      accounts: process.env.PRIVATE_KEY ? [process.env.PRIVATE_KEY] : [],
      chainId: 1,
      gas: 5000000,
      gasPrice: 20000000000, // 20 gwei
    },

    // Goerli 测试网
    goerli: {
      url: `https://goerli.infura.io/v3/${process.env.INFURA_API_KEY}`,
      accounts: process.env.PRIVATE_KEY ? [process.env.PRIVATE_KEY] : [],
      chainId: 5,
      gas: 5000000,
      gasPrice: 10000000000, // 10 gwei
    },

    // Sepolia 测试网
    sepolia: {
      url: `https://sepolia.infura.io/v3/${process.env.INFURA_API_KEY}`,
      accounts: process.env.PRIVATE_KEY ? [process.env.PRIVATE_KEY] : [],
      chainId: 11155111,
      gas: 5000000,
      gasPrice: 10000000000, // 10 gwei
    },

    // Polygon 主网
    polygon: {
      url: `https://polygon-mainnet.infura.io/v3/${process.env.INFURA_API_KEY}`,
      accounts: process.env.PRIVATE_KEY ? [process.env.PRIVATE_KEY] : [],
      chainId: 137,
      gas: 5000000,
      gasPrice: 30000000000, // 30 gwei
    },

    // Polygon Mumbai 测试网
    mumbai: {
      url: `https://polygon-mumbai.infura.io/v3/${process.env.INFURA_API_KEY}`,
      accounts: process.env.PRIVATE_KEY ? [process.env.PRIVATE_KEY] : [],
      chainId: 80001,
      gas: 5000000,
      gasPrice: 10000000000, // 10 gwei
    }
  },

  // 硬编码账户配置（用于部署脚本）
  namedAccounts: {
    deployer: {
      default: 0, // 默认使用第一个账户作为部署者
      localhost: 0,
      mainnet: 0,
      goerli: 0,
      sepolia: 0,
      polygon: 0,
      mumbai: 0,
    },
    feeToSetter: {
      default: 0, // V2工厂的费用设置者，默认与部署者相同
      localhost: 0,
      mainnet: 0,
      goerli: 0,
      sepolia: 0,
      polygon: 0,
      mumbai: 0,
    }
  },

  // Etherscan API配置（用于合约验证）
  etherscan: {
    apiKey: {
      mainnet: process.env.ETHERSCAN_API_KEY,
      goerli: process.env.ETHERSCAN_API_KEY,
      sepolia: process.env.ETHERSCAN_API_KEY,
      polygon: process.env.POLYGONSCAN_API_KEY,
      polygonMumbai: process.env.POLYGONSCAN_API_KEY,
    }
  },

  // Gas报告配置
  gasReporter: {
    enabled: process.env.REPORT_GAS !== undefined,
    currency: "USD",
    outputFile: "gas-report.txt",
    noColors: true,
    coinmarketcap: process.env.COINMARKETCAP_API_KEY,
  },

  // 部署路径配置
  paths: {
    deploy: "deploy",
    deployments: "deployments",
    imports: "imports"
  },

  // hardhat-deploy配置
  external: process.env.HARDHAT_FORK ? {
    contracts: [
      {
        artifacts: "node_modules/@uniswap/v2-core/build",
      },
      {
        artifacts: "node_modules/@uniswap/v3-core/artifacts",
      }
    ],
  } : undefined,

  // Mocha测试配置
  mocha: {
    timeout: 60000, // 60秒超时
    reporter: process.env.CI ? 'json' : 'spec',
  },

  // TypeChain配置（如果使用TypeScript）
  typechain: {
    outDir: "typechain-types",
    target: "ethers-v5",
  },
  
  // 覆盖率配置
  coverage: {
    // 使用我们的专用测试文件
    testfiles: ["test/coverage-test.js"],
    // 跳过不需要测试的文件
    skipFiles: [],
    // 提高超时时间
    mocha: {
      timeout: 100000
    }
  }
};
