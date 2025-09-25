// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "./UniswapV1Exchange.sol";

/**
 * @title UniswapV1Factory
 * @dev Uniswap V1 工厂合约用于创建和管理交易所合约
 * 每个ERC20代币都有一个对应的交易所合约
 * 工厂合约负责创建新的交易所并维护代币到交易所的映射
 */
contract UniswapV1Factory {
    // 代币地址到交易所地址的映射
    mapping(address => address) public tokenToExchange;
    // 交易所地址到代币地址的映射
    mapping(address => address) public exchangeToToken;
    // 交易所计数器
    uint256 public exchangeCount;
    
    // 事件定义
    event NewExchange(address indexed token, address indexed exchange);

    /**
     * @dev 为指定代币创建新的交易所
     * @param token ERC20代币合约地址
     * @return exchange 新创建的交易所合约地址
     */
    function createExchange(address token) external returns (address exchange) {
        // 检查代币地址不为空
        require(token != address(0), "Invalid token address");
        // 检查该代币还没有对应的交易所
        require(tokenToExchange[token] == address(0), "Exchange already exists");
        
        // 创建新的交易所合约
        UniswapV1Exchange newExchange = new UniswapV1Exchange(token);
        exchange = address(newExchange);
        
        // 更新映射关系
        tokenToExchange[token] = exchange;
        exchangeToToken[exchange] = token;
        
        // 增加交易所计数
        exchangeCount++;
        
        // 触发事件
        emit NewExchange(token, exchange);
        
        return exchange;
    }

    /**
     * @dev 获取指定代币对应的交易所地址
     * @param token ERC20代币合约地址
     * @return 交易所合约地址
     */
    function getExchange(address token) external view returns (address) {
        return tokenToExchange[token];
    }

    /**
     * @dev 获取指定交易所对应的代币地址
     * @param exchange 交易所合约地址
     * @return 代币合约地址
     */
    function getToken(address exchange) external view returns (address) {
        return exchangeToToken[exchange];
    }
} 