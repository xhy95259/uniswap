module.exports = {
  // 排除不需要覆盖率测试的文件
  skipFiles: [],
  
  // 配置测试脚本
  testCommand: 'npx hardhat test --network hardhat',
  
  // 配置环境变量
  providerOptions: {
    // 避免超时问题
    timeout: 60000
  },
  
  // 使用本地的hardhat网络
  mocha: {
    enableTimeouts: false
  },
  
  // 配置覆盖率报告
  configureYulOptimizer: true,
  
  // 修复ethers v6 API兼容性问题
  measureStatementCoverage: true,
  measureFunctionCoverage: true,
  
  // 使用自定义的ethers实例
  istanbulReporter: ['html', 'lcov', 'text', 'json'],
  
  // 覆盖率阈值
  coverageThreshold: {
    global: {
      statements: 90,
      branches: 90,
      functions: 90,
      lines: 90
    }
  }
}; 