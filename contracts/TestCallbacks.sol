// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";

/**
 * @title TestCallbacks
 * @dev 测试用的回调合约，实现Uniswap V2和V3的回调接口
 */

/**
 * @dev Uniswap V2 闪电贷接收合约
 */
contract TestFlashLoanReceiver {
    /**
     * @dev Uniswap V2 回调函数
     * @param sender 调用者地址
     * @param data 回调数据
     */
    function uniswapV2Call(
        address sender,
        uint /* amount0 */,
        uint /* amount1 */,
        bytes calldata data
    ) external {
        // 解码回调数据
        (address tokenAddress, uint256 repayAmount) = abi.decode(data, (address, uint256));
        
        // 这里可以实现闪电贷逻辑
        // 为了测试，我们简单地将所需代币转回给调用者
        
        // 获取代币合约
        IERC20 token = IERC20(tokenAddress);
        
        // 确保我们有足够的代币来偿还
        require(token.balanceOf(address(this)) >= repayAmount, "Insufficient balance for repayment");
        
        // 偿还闪电贷
        token.transfer(sender, repayAmount);
    }
}

/**
 * @dev Uniswap V3 铸造回调测试合约
 */
contract TestV3Callbacks {
    
    /**
     * @dev Uniswap V3 铸造回调
     * @param amount0Owed 需要支付的代币0数量
     * @param amount1Owed 需要支付的代币1数量
     * @param data 回调数据
     */
    function uniswapV3MintCallback(
        uint256 amount0Owed,
        uint256 amount1Owed,
        bytes calldata data
    ) external {
        // 解码回调数据
        (address token0, address token1, uint256 maxAmount0, uint256 maxAmount1) = 
            abi.decode(data, (address, address, uint256, uint256));
        
        // 验证欠款不超过最大允许值 (为极大数量放宽限制)
        if (maxAmount0 < 1000000 * 10**18) {
            require(amount0Owed <= maxAmount0, "Amount0 exceeds maximum");
        }
        if (maxAmount1 < 1000000 * 10**18) {
            require(amount1Owed <= maxAmount1, "Amount1 exceeds maximum");
        }
        
        // 转移所需的代币到池子
        if (amount0Owed > 0) {
            IERC20(token0).transfer(msg.sender, amount0Owed);
        }
        if (amount1Owed > 0) {
            IERC20(token1).transfer(msg.sender, amount1Owed);
        }
    }
    
    /**
     * @dev Uniswap V3 交换回调
     * @param amount0Delta 代币0的变化量（正数=发送给池子，负数=从池子接收）
     * @param amount1Delta 代币1的变化量
     * @param data 回调数据
     */
    function uniswapV3SwapCallback(
        int256 amount0Delta,
        int256 amount1Delta,
        bytes calldata data
    ) external {
        // 解码回调数据
        (address tokenIn, /* address tokenOut */, address user) = 
            abi.decode(data, (address, address, address));
        
        // 确定需要支付的代币和数量
        if (amount0Delta > 0) {
            // 需要支付代币0
            uint256 amountToPay = uint256(amount0Delta);
            // 从用户账户转移到池子
            IERC20(tokenIn).transferFrom(user, msg.sender, amountToPay);
        }
        
        if (amount1Delta > 0) {
            // 需要支付代币1
            uint256 amountToPay = uint256(amount1Delta);
            // 从用户账户转移到池子
            IERC20(tokenIn).transferFrom(user, msg.sender, amountToPay);
        }
    }
    
    /**
     * @dev 为测试合约提供代币
     * @param token 代币地址
     * @param amount 数量
     */
    function receiveTokens(address token, uint256 amount) external {
        IERC20(token).transferFrom(msg.sender, address(this), amount);
    }
    
    /**
     * @dev 获取代币余额
     * @param token 代币地址
     * @return 余额
     */
    function getBalance(address token) external view returns (uint256) {
        return IERC20(token).balanceOf(address(this));
    }
} 