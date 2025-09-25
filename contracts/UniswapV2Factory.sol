// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "./UniswapV2Pair.sol";

/**
 * @title UniswapV2Factory
 * @dev Uniswap V2 工厂合约用于创建和管理交易对合约
 * 相比V1的主要改进：
 * 1. 支持任意ERC20代币之间的交易对
 * 2. 使用CREATE2确定性部署，可预测交易对地址
 * 3. 引入协议费用机制
 */
contract UniswapV2Factory {
    // 协议费用接收地址
    address public feeTo;
    // 费用设置权限地址
    address public feeToSetter;

    // 交易对映射：token0 => token1 => pair
    mapping(address => mapping(address => address)) public getPair;
    // 所有交易对数组
    address[] public allPairs;

    // 事件定义
    event PairCreated(address indexed token0, address indexed token1, address pair, uint);

    /**
     * @dev 构造函数初始化工厂
     * @param _feeToSetter 费用设置权限地址
     */
    constructor(address _feeToSetter) {
        // 设置费用设置权限地址
        feeToSetter = _feeToSetter;
    }

    /**
     * @dev 获取所有交易对数量
     * @return 交易对总数
     */
    function allPairsLength() external view returns (uint) {
        return allPairs.length;
    }

    /**
     * @dev 创建新的交易对
     * @param tokenA 代币A地址
     * @param tokenB 代币B地址
     * @return pair 新创建的交易对地址
     */
    function createPair(address tokenA, address tokenB) external returns (address pair) {
        // 检查两个代币地址不相同
        require(tokenA != tokenB, 'UniswapV2: IDENTICAL_ADDRESSES');
        
        // 对代币地址进行排序，确保token0 < token1
        (address token0, address token1) = tokenA < tokenB ? (tokenA, tokenB) : (tokenB, tokenA);
        
        // 检查token0不为零地址
        require(token0 != address(0), 'UniswapV2: ZERO_ADDRESS');
        
        // 检查交易对是否已存在
        require(getPair[token0][token1] == address(0), 'UniswapV2: PAIR_EXISTS');
        
        // 获取交易对合约字节码
        bytes memory bytecode = type(UniswapV2Pair).creationCode;
        
        // 生成salt（用于CREATE2）
        bytes32 salt = keccak256(abi.encodePacked(token0, token1));
        
        // 使用内联汇编进行CREATE2部署
        assembly {
            // CREATE2(value, offset, size, salt)
            // value: 发送的ETH数量（0）
            // offset: 字节码在内存中的起始位置
            // size: 字节码长度
            // salt: 用于生成地址的盐值
            pair := create2(0, add(bytecode, 32), mload(bytecode), salt)
        }
        
        // 初始化交易对
        UniswapV2Pair(pair).initialize(token0, token1);
        
        // 更新映射关系（双向映射）
        getPair[token0][token1] = pair;
        getPair[token1][token0] = pair;
        
        // 添加到所有交易对数组
        allPairs.push(pair);
        
        // 触发事件
        emit PairCreated(token0, token1, pair, allPairs.length);
    }

    /**
     * @dev 设置协议费用接收地址（只能由feeToSetter调用）
     * @param _feeTo 新的费用接收地址
     */
    function setFeeTo(address _feeTo) external {
        require(msg.sender == feeToSetter, 'UniswapV2: FORBIDDEN');
        feeTo = _feeTo;
    }

    /**
     * @dev 设置费用设置权限地址（只能由当前feeToSetter调用）
     * @param _feeToSetter 新的费用设置权限地址
     */
    function setFeeToSetter(address _feeToSetter) external {
        require(msg.sender == feeToSetter, 'UniswapV2: FORBIDDEN');
        feeToSetter = _feeToSetter;
    }
} 