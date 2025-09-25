// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

/**
 * @title UniswapV1Exchange
 * @dev Uniswap V1 实现了一个简单的自动做市商（AMM）模型
 * 每个交易对都有一个独立的合约，使用恒定乘积公式 x * y = k
 * 其中 x 是 ETH 储备量，y 是 ERC20 代币储备量，k 是常数
 */
contract UniswapV1Exchange is ReentrancyGuard {
    // 代币合约地址
    IERC20 public token;
    // 工厂合约地址
    address public factory;
    // 流动性提供者代币总供应量
    uint256 public totalSupply;
    // 流动性提供者代币余额映射
    mapping(address => uint256) public balanceOf;
    
    // 事件定义
    event TokenPurchase(address indexed buyer, uint256 indexed eth_sold, uint256 indexed tokens_bought);
    event EthPurchase(address indexed buyer, uint256 indexed tokens_sold, uint256 indexed eth_bought);
    event AddLiquidity(address indexed provider, uint256 indexed eth_amount, uint256 indexed token_amount);
    event RemoveLiquidity(address indexed provider, uint256 indexed eth_amount, uint256 indexed token_amount);
    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);

    /**
     * @dev 构造函数初始化交易所
     * @param _token ERC20代币合约地址
     */
    constructor(address _token) {
        // 确保代币地址不为空
        require(_token != address(0), "Invalid token address");
        // 设置代币合约
        token = IERC20(_token);
        // 设置工厂合约为部署者
        factory = msg.sender;
    }

    /**
     * @dev 添加流动性到交易对
     * @param min_liquidity 期望获得的最小流动性代币数量
     * @param max_tokens 愿意提供的最大代币数量
     * @param deadline 交易截止时间
     * @return 实际铸造的流动性代币数量
     */
    function addLiquidity(
        uint256 min_liquidity,
        uint256 max_tokens,
        uint256 deadline
    ) external payable nonReentrant returns (uint256) {
        // 检查交易是否在截止时间内
        require(deadline > block.timestamp, "Transaction expired");
        // 检查ETH数量大于0
        require(msg.value > 0, "ETH amount must be greater than 0");
        // 检查最大代币数量大于0
        require(max_tokens > 0, "Max tokens must be greater than 0");

        // 获取当前合约中的代币余额
        uint256 token_reserve = token.balanceOf(address(this));
        uint256 liquidity_minted;

        if (totalSupply == 0) {
            // 首次添加流动性
            // 流动性代币数量等于ETH数量
            liquidity_minted = msg.value;
            // 从用户转入代币
            require(token.transferFrom(msg.sender, address(this), max_tokens), "Token transfer failed");
        } else {
            // 计算需要的代币数量，保持比例一致
            // token_amount = (eth_amount * token_reserve) / eth_reserve
            uint256 eth_reserve = address(this).balance - msg.value;
            uint256 token_amount = (msg.value * token_reserve) / eth_reserve;
            
            // 检查所需代币数量不超过最大限制
            require(token_amount <= max_tokens, "Token amount exceeds maximum");
            
            // 计算铸造的流动性代币数量
            // liquidity = (eth_amount * total_supply) / eth_reserve
            liquidity_minted = (msg.value * totalSupply) / eth_reserve;
            
            // 从用户转入代币
            require(token.transferFrom(msg.sender, address(this), token_amount), "Token transfer failed");
        }

        // 检查铸造的流动性代币数量满足最小要求
        require(liquidity_minted >= min_liquidity, "Insufficient liquidity minted");
        
        // 更新用户流动性代币余额和总供应量
        balanceOf[msg.sender] += liquidity_minted;
        totalSupply += liquidity_minted;
        
        // 触发事件
        emit AddLiquidity(msg.sender, msg.value, max_tokens);
        emit Transfer(address(0), msg.sender, liquidity_minted);
        
        return liquidity_minted;
    }

    /**
     * @dev 移除流动性
     * @param amount 要销毁的流动性代币数量
     * @param min_eth 期望获得的最小ETH数量
     * @param min_tokens 期望获得的最小代币数量
     * @param deadline 交易截止时间
     * @return eth_amount 实际获得的ETH数量
     * @return token_amount 实际获得的代币数量
     */
    function removeLiquidity(
        uint256 amount,
        uint256 min_eth,
        uint256 min_tokens,
        uint256 deadline
    ) external nonReentrant returns (uint256 eth_amount, uint256 token_amount) {
        // 检查交易是否在截止时间内
        require(deadline > block.timestamp, "Transaction expired");
        // 检查用户有足够的流动性代币
        require(balanceOf[msg.sender] >= amount, "Insufficient liquidity tokens");
        // 检查销毁数量大于0
        require(amount > 0, "Amount must be greater than 0");

        // 计算用户应得的ETH和代币数量
        // eth_amount = (amount * eth_reserve) / total_supply
        // token_amount = (amount * token_reserve) / total_supply
        uint256 eth_reserve = address(this).balance;
        uint256 token_reserve = token.balanceOf(address(this));
        
        eth_amount = (amount * eth_reserve) / totalSupply;
        token_amount = (amount * token_reserve) / totalSupply;
        
        // 检查获得的数量满足最小要求
        require(eth_amount >= min_eth, "ETH amount below minimum");
        require(token_amount >= min_tokens, "Token amount below minimum");
        
        // 更新用户流动性代币余额和总供应量
        balanceOf[msg.sender] -= amount;
        totalSupply -= amount;
        
        // 转移ETH和代币给用户
        payable(msg.sender).transfer(eth_amount);
        require(token.transfer(msg.sender, token_amount), "Token transfer failed");
        
        // 触发事件
        emit RemoveLiquidity(msg.sender, eth_amount, token_amount);
        emit Transfer(msg.sender, address(0), amount);
    }

    /**
     * @dev 使用ETH购买代币
     * @param min_tokens 期望获得的最小代币数量
     * @param deadline 交易截止时间
     * @return tokens_bought 实际购买的代币数量
     */
    function ethToTokenSwapInput(
        uint256 min_tokens,
        uint256 deadline
    ) external payable nonReentrant returns (uint256 tokens_bought) {
        // 检查交易是否在截止时间内
        require(deadline > block.timestamp, "Transaction expired");
        // 检查ETH数量大于0
        require(msg.value > 0, "ETH amount must be greater than 0");
        
        // 获取输出代币数量
        tokens_bought = getEthToTokenInputPrice(msg.value);
        
        // 检查输出数量满足最小要求
        require(tokens_bought >= min_tokens, "Tokens bought below minimum");
        
        // 转移代币给用户
        require(token.transfer(msg.sender, tokens_bought), "Token transfer failed");
        
        // 触发事件
        emit TokenPurchase(msg.sender, msg.value, tokens_bought);
    }

    /**
     * @dev 使用代币购买ETH
     * @param tokens_sold 要出售的代币数量
     * @param min_eth 期望获得的最小ETH数量
     * @param deadline 交易截止时间
     * @return eth_bought 实际购买的ETH数量
     */
    function tokenToEthSwapInput(
        uint256 tokens_sold,
        uint256 min_eth,
        uint256 deadline
    ) external nonReentrant returns (uint256 eth_bought) {
        // 检查交易是否在截止时间内
        require(deadline > block.timestamp, "Transaction expired");
        // 检查代币数量大于0
        require(tokens_sold > 0, "Token amount must be greater than 0");
        
        // 获取输出ETH数量
        eth_bought = getTokenToEthInputPrice(tokens_sold);
        
        // 检查输出数量满足最小要求
        require(eth_bought >= min_eth, "ETH bought below minimum");
        
        // 从用户转入代币
        require(token.transferFrom(msg.sender, address(this), tokens_sold), "Token transfer failed");
        
        // 转移ETH给用户
        payable(msg.sender).transfer(eth_bought);
        
        // 触发事件
        emit EthPurchase(msg.sender, tokens_sold, eth_bought);
    }

    /**
     * @dev 计算使用ETH购买代币的输出数量
     * @param eth_sold 出售的ETH数量
     * @return 可以购买的代币数量
     */
    function getEthToTokenInputPrice(uint256 eth_sold) public view returns (uint256) {
        // 检查输入数量大于0
        require(eth_sold > 0, "ETH sold must be greater than 0");
        
        // 获取当前储备量
        uint256 eth_reserve = address(this).balance;
        uint256 token_reserve = token.balanceOf(address(this));
        
        // 使用恒定乘积公式计算输出
        // 考虑0.3%的手续费
        // tokens_bought = (token_reserve * eth_sold * 997) / (eth_reserve * 1000 + eth_sold * 997)
        return getInputPrice(eth_sold, eth_reserve, token_reserve);
    }

    /**
     * @dev 计算使用代币购买ETH的输出数量
     * @param tokens_sold 出售的代币数量
     * @return 可以购买的ETH数量
     */
    function getTokenToEthInputPrice(uint256 tokens_sold) public view returns (uint256) {
        // 检查输入数量大于0
        require(tokens_sold > 0, "Tokens sold must be greater than 0");
        
        // 获取当前储备量
        uint256 eth_reserve = address(this).balance;
        uint256 token_reserve = token.balanceOf(address(this));
        
        // 使用恒定乘积公式计算输出
        return getInputPrice(tokens_sold, token_reserve, eth_reserve);
    }

    /**
     * @dev 通用价格计算函数
     * @param input_amount 输入数量
     * @param input_reserve 输入资产储备量
     * @param output_reserve 输出资产储备量
     * @return 输出数量
     */
    function getInputPrice(
        uint256 input_amount,
        uint256 input_reserve,  
        uint256 output_reserve  
    ) private pure returns (uint256) {
        // 检查储备量大于0
        require(input_reserve > 0 && output_reserve > 0, "Invalid reserves");
        
        // 计算包含手续费的输入数量（0.3%手续费）
        uint256 input_amount_with_fee = input_amount * 997;
        // 计算分子：输入数量 * 输出储备量
        uint256 numerator = input_amount_with_fee * output_reserve;
        // 计算分母：输入储备量 * 1000 + 包含手续费的输入数量
        uint256 denominator = input_reserve * 1000 + input_amount_with_fee;
        
        // 返回输出数量
        return numerator / denominator;
    }

    /**
     * @dev 获取ETH储备量
     * @return ETH储备量
     */
    function getEthReserve() external view returns (uint256) {
        return address(this).balance;
    }

    /**
     * @dev 获取代币储备量
     * @return 代币储备量
     */
    function getTokenReserve() external view returns (uint256) {
        return token.balanceOf(address(this));
    }
} 