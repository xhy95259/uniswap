// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

/**
 * @title UniswapV3Pool (简化测试版)
 * @dev 这是一个简化的Uniswap V3池合约实现，用于测试和学习目的
 * 包含了V3的核心概念但简化了复杂的数学计算
 */
contract UniswapV3Pool is ReentrancyGuard {
    // 池子不可变参数
    address public immutable factory;    // 工厂合约地址
    address public immutable token0;     // 代币0地址
    address public immutable token1;     // 代币1地址
    uint24 public immutable fee;        // 费率（以百万分之一为单位）
    int24 public immutable tickSpacing; // tick间距

    // 回调合约地址
    address public callbackContract;

    // 池子状态
    struct Slot0 {
        uint160 sqrtPriceX96;           // 当前价格的平方根（96位定点数）
        int24 tick;                     // 当前tick
        uint16 observationIndex;        // 观察数组的当前索引
        uint16 observationCardinality;  // 观察数组的当前基数
        uint16 observationCardinalityNext; // 观察数组的下一个基数
        uint8 feeProtocol;              // 协议费用
        bool unlocked;                  // 重入锁
    }
    Slot0 public slot0;

    // 费用增长全局变量
    uint256 public feeGrowthGlobal0X128; // 代币0的每单位流动性累积费用
    uint256 public feeGrowthGlobal1X128; // 代币1的每单位流动性累积费用

    // 协议费用累积
    uint128 public protocolFees0; // 代币0的协议费用
    uint128 public protocolFees1; // 代币1的协议费用

    // 流动性
    uint128 public liquidity; // 当前可用流动性

    // tick信息映射（简化版）
    mapping(int24 => TickInfo) public ticks;
    
    // 流动性位置信息（简化版）
    mapping(bytes32 => PositionInfo) public positions;

    // 观察数组（简化版）
    mapping(uint256 => Observation) public observations;

    // 结构体定义
    struct TickInfo {
        uint128 liquidityGross;          // 在此tick处的总流动性
        int128 liquidityNet;             // 跨越此tick时流动性的净变化
        bool initialized;                // 此tick是否已初始化
    }

    struct PositionInfo {
        uint128 liquidity;               // 此位置的流动性数量
        uint256 feeGrowthInside0LastX128; // 代币0在此位置内的最后费用增长
        uint256 feeGrowthInside1LastX128; // 代币1在此位置内的最后费用增长
        uint128 tokensOwed0;             // 欠此位置的代币0费用
        uint128 tokensOwed1;             // 欠此位置的代币1费用
    }

    struct Observation {
        uint32 blockTimestamp;
        int56 tickCumulative;
        bool initialized;
    }

    // 事件定义
    event Initialize(uint160 sqrtPriceX96, int24 tick);
    event Mint(
        address sender,
        address indexed owner,
        int24 indexed tickLower,
        int24 indexed tickUpper,
        uint128 amount,
        uint256 amount0,
        uint256 amount1
    );
    event Burn(
        address indexed owner,
        int24 indexed tickLower,
        int24 indexed tickUpper,
        uint128 amount,
        uint256 amount0,
        uint256 amount1
    );
    event Swap(
        address indexed sender,
        address indexed recipient,
        int256 amount0,
        int256 amount1,
        uint160 sqrtPriceX96,
        uint128 liquidity,
        int24 tick
    );
    event Flash(
        address indexed recipient,
        uint256 amount0,
        uint256 amount1,
        uint256 paid0,
        uint256 paid1
    );

    // 修饰符
    modifier lock() {
        require(slot0.unlocked, "LOK");
        slot0.unlocked = false;
        _;
        slot0.unlocked = true;
    }

    /**
     * @dev 构造函数
     */
    constructor(
        address _factory,
        address _token0,
        address _token1,
        uint24 _fee,
        int24 _tickSpacing
    ) {
        factory = _factory;
        token0 = _token0;
        token1 = _token1;
        fee = _fee;
        tickSpacing = _tickSpacing;
        slot0.unlocked = true;
    }

    /**
     * @dev 设置回调合约地址
     * @param _callbackContract 回调合约地址
     */
    function setCallback(address _callbackContract) external {
        callbackContract = _callbackContract;
    }

    /**
     * @dev 初始化池子
     */
    function initialize(uint160 sqrtPriceX96) external {
        require(slot0.sqrtPriceX96 == 0, "AI");
        
        slot0.sqrtPriceX96 = sqrtPriceX96;
        slot0.tick = _getTickAtSqrtRatio(sqrtPriceX96);
        
        emit Initialize(sqrtPriceX96, slot0.tick);
    }

    /**
     * @dev 添加流动性
     */
    function mint(
        address recipient,
        int24 tickLower,
        int24 tickUpper,
        uint128 amount,
        bytes calldata data
    ) external lock nonReentrant returns (uint256 amount0, uint256 amount1) {
        require(amount > 0, "Invalid amount");
        require(tickLower < tickUpper, "Invalid tick range");
        require(tickLower % tickSpacing == 0, "Invalid lower tick");
        require(tickUpper % tickSpacing == 0, "Invalid upper tick");

        // 极简化的流动性计算(用于测试目的)
        // 返回固定的小数量，避免复杂的数学计算
        amount0 = uint256(amount) / 100; // 1%的amount0
        amount1 = uint256(amount) / 100; // 1%的amount1

        // 更新位置
        bytes32 positionKey = keccak256(abi.encodePacked(recipient, tickLower, tickUpper));
        PositionInfo storage position = positions[positionKey];
        position.liquidity += amount;

        // 更新全局流动性
        if (tickLower <= slot0.tick && slot0.tick < tickUpper) {
            liquidity += amount;
        }

        // 执行回调以收集代币
        if (callbackContract != address(0)) {
            IUniswapV3MintCallback(callbackContract).uniswapV3MintCallback(amount0, amount1, data);
        } else {
            IUniswapV3MintCallback(msg.sender).uniswapV3MintCallback(amount0, amount1, data);
        }

        // 触发事件
        emit Mint(msg.sender, recipient, tickLower, tickUpper, amount, amount0, amount1);
    }

    /**
     * @dev 移除流动性
     */
    function burn(
        int24 tickLower,
        int24 tickUpper,
        uint128 amount
    ) external lock nonReentrant returns (uint256 amount0, uint256 amount1) {
        require(amount > 0, "Invalid amount");

        // 获取位置
        bytes32 positionKey = keccak256(abi.encodePacked(msg.sender, tickLower, tickUpper));
        PositionInfo storage position = positions[positionKey];
        require(position.liquidity >= amount, "Insufficient liquidity");

        // 极简化的代币计算 (用于测试目的)
        amount0 = uint256(amount) / 100;
        amount1 = uint256(amount) / 100;

        // 更新位置
        position.liquidity -= amount;
        position.tokensOwed0 += uint128(amount0);
        position.tokensOwed1 += uint128(amount1);

        // 更新全局流动性
        if (tickLower <= slot0.tick && slot0.tick < tickUpper) {
            liquidity -= amount;
        }

        // 转移代币
        if (amount0 > 0) IERC20(token0).transfer(msg.sender, amount0);
        if (amount1 > 0) IERC20(token1).transfer(msg.sender, amount1);

        // 触发事件
        emit Burn(msg.sender, tickLower, tickUpper, amount, amount0, amount1);
    }

    /**
     * @dev 执行代币交换
     */
    function swap(
        address recipient,
        bool zeroForOne,
        int256 amountSpecified,
        uint160 /* sqrtPriceLimitX96 */,
        bytes calldata data
    ) external lock nonReentrant returns (int256 amount0, int256 amount1) {
        require(amountSpecified != 0, 'AS');
        
        // 简化的交换逻辑
        uint256 amountIn = uint256(amountSpecified > 0 ? amountSpecified : -amountSpecified);
        uint256 amountOut;

        if (zeroForOne) {
            // Token0 -> Token1
            // 简化的价格影响计算
            amountOut = (amountIn * 997 * IERC20(token1).balanceOf(address(this))) / 
                       (IERC20(token0).balanceOf(address(this)) * 1000 + amountIn * 997);
            
            amount0 = int256(amountIn);
            amount1 = -int256(amountOut);
            
            // 更新价格（简化）
            slot0.sqrtPriceX96 = uint160(uint256(slot0.sqrtPriceX96) * 995 / 1000);
            slot0.tick = _getTickAtSqrtRatio(slot0.sqrtPriceX96);
        } else {
            // Token1 -> Token0
            amountOut = (amountIn * 997 * IERC20(token0).balanceOf(address(this))) / 
                       (IERC20(token1).balanceOf(address(this)) * 1000 + amountIn * 997);
            
            amount0 = -int256(amountOut);
            amount1 = int256(amountIn);
            
            // 更新价格（简化）
            slot0.sqrtPriceX96 = uint160(uint256(slot0.sqrtPriceX96) * 1005 / 1000);
            slot0.tick = _getTickAtSqrtRatio(slot0.sqrtPriceX96);
        }

        // 转移输出代币
        if (amount0 < 0) IERC20(token0).transfer(recipient, uint256(-amount0));
        if (amount1 < 0) IERC20(token1).transfer(recipient, uint256(-amount1));

        // 执行回调以收集输入代币
        if (callbackContract != address(0)) {
            IUniswapV3SwapCallback(callbackContract).uniswapV3SwapCallback(amount0, amount1, data);
        } else {
            IUniswapV3SwapCallback(msg.sender).uniswapV3SwapCallback(amount0, amount1, data);
        }

        // 触发事件
        emit Swap(msg.sender, recipient, amount0, amount1, slot0.sqrtPriceX96, liquidity, slot0.tick);
    }

    /**
     * @dev 简化的tick计算函数
     */
    function _getTickAtSqrtRatio(uint160 sqrtPriceX96) internal pure returns (int24 tick) {
        // 这是一个简化的实现，实际V3使用复杂的数学库
        if (sqrtPriceX96 < 79228162514264337593543950336) {
            return -1000;
        } else if (sqrtPriceX96 > 79228162514264337593543950336) {
            return 1000;
        } else {
            return 0;
        }
    }

    /**
     * @dev 获取代币0余额
     */
    function balance0() external view returns (uint256) {
        return IERC20(token0).balanceOf(address(this));
    }

    /**
     * @dev 获取代币1余额
     */
    function balance1() external view returns (uint256) {
        return IERC20(token1).balanceOf(address(this));
    }
}

/**
 * @dev 回调接口
 */
interface IUniswapV3MintCallback {
    function uniswapV3MintCallback(uint256 amount0Owed, uint256 amount1Owed, bytes calldata data) external;
}

interface IUniswapV3SwapCallback {
    function uniswapV3SwapCallback(int256 amount0Delta, int256 amount1Delta, bytes calldata data) external;
} 
