// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

/**
 * @title UniswapV2Pair
 * @dev Uniswap V2 交易对合约实现了改进的自动做市商（AMM）模型
 * 相比V1的主要改进：
 * 1. 支持任意ERC20代币之间的直接交易（不再需要ETH作为中介）
 * 2. 引入价格预言机功能
 * 3. 改进的流动性代币机制
 * 4. 闪电贷功能
 */
contract UniswapV2Pair is ERC20, ReentrancyGuard {
    // 最小流动性锁定数量，防止除零错误
    uint256 public constant MINIMUM_LIQUIDITY = 10**3;
    // 选择器用于安全的代币转账
    bytes4 private constant SELECTOR = bytes4(keccak256(bytes('transfer(address,uint256)')));

    // 工厂合约地址
    address public factory;
    // 代币A合约地址
    address public token0;
    // 代币B合约地址
    address public token1;

    // 储备量（使用112位存储以节省gas）
    uint112 private reserve0;           // 代币0的储备量
    uint112 private reserve1;           // 代币1的储备量
    uint32  private blockTimestampLast; // 最后更新时间戳

    // 价格累积值，用于价格预言机
    uint256 public price0CumulativeLast;
    uint256 public price1CumulativeLast;
    // K值的最后记录
    uint256 public kLast;

    // 事件定义
    event Mint(address indexed sender, uint256 amount0, uint256 amount1);
    event Burn(address indexed sender, uint256 amount0, uint256 amount1, address indexed to);
    event Swap(
        address indexed sender,
        uint256 amount0In,
        uint256 amount1In,
        uint256 amount0Out,
        uint256 amount1Out,
        address indexed to
    );
    event Sync(uint112 reserve0, uint112 reserve1);

    /**
     * @dev 构造函数初始化交易对
     */
    constructor() ERC20("Uniswap V2", "UNI-V2") {
        // 设置工厂合约为部署者
        factory = msg.sender;
    }

    /**
     * @dev 初始化交易对的代币地址（只能由工厂调用一次）
     * @param _token0 代币0地址
     * @param _token1 代币1地址
     */
    function initialize(address _token0, address _token1) external {
        // 只能由工厂合约调用
        require(msg.sender == factory, 'UniswapV2: FORBIDDEN');
        // 设置代币地址
        token0 = _token0;
        token1 = _token1;
    }

    /**
     * @dev 获取当前储备量
     * @return _reserve0 代币0储备量
     * @return _reserve1 代币1储备量
     * @return _blockTimestampLast 最后更新时间戳
     */
    function getReserves() public view returns (uint112 _reserve0, uint112 _reserve1, uint32 _blockTimestampLast) {
        _reserve0 = reserve0;
        _reserve1 = reserve1;
        _blockTimestampLast = blockTimestampLast;
    }

    /**
     * @dev 安全的代币转账函数
     * @param token 代币地址
     * @param to 接收者地址
     * @param value 转账数量
     */
    function _safeTransfer(address token, address to, uint256 value) private {
        // 调用代币合约的transfer函数
        (bool success, bytes memory data) = token.call(abi.encodeWithSelector(SELECTOR, to, value));
        // 检查调用是否成功且返回值为true
        require(success && (data.length == 0 || abi.decode(data, (bool))), 'UniswapV2: TRANSFER_FAILED');
    }

    /**
     * @dev 更新储备量和价格累积值
     * @param balance0 代币0的新余额
     * @param balance1 代币1的新余额
     * @param _reserve0 代币0的旧储备量
     * @param _reserve1 代币1的旧储备量
     */
    function _update(uint256 balance0, uint256 balance1, uint112 _reserve0, uint112 _reserve1) private {
        // 检查余额不会溢出
        require(balance0 <= type(uint112).max && balance1 <= type(uint112).max, 'UniswapV2: OVERFLOW');
        
        // 计算时间差
        uint32 blockTimestamp = uint32(block.timestamp % 2**32);
        uint32 timeElapsed = blockTimestamp - blockTimestampLast;
        
        // 如果有时间流逝且储备量大于0，更新价格累积值
        if (timeElapsed > 0 && _reserve0 != 0 && _reserve1 != 0) {
            // 使用UQ112x112格式计算价格（防止溢出）
            // price0 = reserve1 / reserve0
            // price1 = reserve0 / reserve1
            price0CumulativeLast += uint256(_reserve1) * (2**112) / _reserve0 * timeElapsed;
            price1CumulativeLast += uint256(_reserve0) * (2**112) / _reserve1 * timeElapsed;
        }
        
        // 更新储备量和时间戳
        reserve0 = uint112(balance0);
        reserve1 = uint112(balance1);
        blockTimestampLast = blockTimestamp;
        
        // 触发同步事件
        emit Sync(reserve0, reserve1);
    }

    /**
     * @dev 收取协议费用（如果开启）
     * @param _reserve0 代币0储备量
     * @param _reserve1 代币1储备量
     * @return feeOn 是否开启协议费用
     */
    function _mintFee(uint112 _reserve0, uint112 _reserve1) private returns (bool feeOn) {
        // 获取工厂合约的费用接收地址
        address feeTo = IUniswapV2Factory(factory).feeTo();
        feeOn = feeTo != address(0);
        uint256 _kLast = kLast;
        
        if (feeOn) {
            if (_kLast != 0) {
                // 计算当前K值
                uint256 rootK = sqrt(uint256(_reserve0) * _reserve1);
                uint256 rootKLast = sqrt(_kLast);
                
                if (rootK > rootKLast) {
                    // 计算协议费用
                    uint256 numerator = totalSupply() * (rootK - rootKLast);
                    uint256 denominator = rootK * 5 + rootKLast;
                    uint256 liquidity = numerator / denominator;
                    
                    // 铸造协议费用代币
                    if (liquidity > 0) _mint(feeTo, liquidity);
                }
            }
        } else if (_kLast != 0) {
            // 如果关闭协议费用，清零kLast
            kLast = 0;
        }
    }

    /**
     * @dev 添加流动性（铸造流动性代币）
     * @param to 流动性代币接收者
     * @return liquidity 铸造的流动性代币数量
     */
    function mint(address to) external nonReentrant returns (uint256 liquidity) {
        // 获取当前储备量
        (uint112 _reserve0, uint112 _reserve1,) = getReserves();
        // 获取当前合约中的代币余额
        uint256 balance0 = IERC20(token0).balanceOf(address(this));
        uint256 balance1 = IERC20(token1).balanceOf(address(this));
        // 计算新增的代币数量
        uint256 amount0 = balance0 - _reserve0;
        uint256 amount1 = balance1 - _reserve1;

        // 收取协议费用
        bool feeOn = _mintFee(_reserve0, _reserve1);
        uint256 _totalSupply = totalSupply();
        
        if (_totalSupply == 0) {
            // 首次添加流动性
            // 流动性 = sqrt(amount0 * amount1) - MINIMUM_LIQUIDITY
            liquidity = sqrt(amount0 * amount1) - MINIMUM_LIQUIDITY;
            // 永久锁定最小流动性到合约地址而不是零地址
            _mint(address(this), MINIMUM_LIQUIDITY);
        } else {
            // 后续添加流动性，保持比例
            // liquidity = min(amount0 * totalSupply / reserve0, amount1 * totalSupply / reserve1)
            liquidity = min(amount0 * _totalSupply / _reserve0, amount1 * _totalSupply / _reserve1);
        }
        
        // 检查流动性大于0
        require(liquidity > 0, 'UniswapV2: INSUFFICIENT_LIQUIDITY_MINTED');
        
        // 铸造流动性代币
        _mint(to, liquidity);
        
        // 更新储备量
        _update(balance0, balance1, _reserve0, _reserve1);
        
        // 更新kLast（如果开启协议费用）
        if (feeOn) kLast = uint256(reserve0) * reserve1;
        
        // 触发事件
        emit Mint(msg.sender, amount0, amount1);
    }

    /**
     * @dev 移除流动性（销毁流动性代币）
     * @param to 代币接收者
     * @return amount0 返还的代币0数量
     * @return amount1 返还的代币1数量
     */
    function burn(address to) external nonReentrant returns (uint256 amount0, uint256 amount1) {
        // 获取当前储备量
        (uint112 _reserve0, uint112 _reserve1,) = getReserves();
        address _token0 = token0;
        address _token1 = token1;
        // 获取当前合约中的代币余额
        uint256 balance0 = IERC20(_token0).balanceOf(address(this));
        uint256 balance1 = IERC20(_token1).balanceOf(address(this));
        // 获取要销毁的流动性代币数量
        uint256 liquidity = balanceOf(address(this));

        // 收取协议费用
        bool feeOn = _mintFee(_reserve0, _reserve1);
        uint256 _totalSupply = totalSupply();
        
        // 计算返还的代币数量（按比例）
        amount0 = liquidity * balance0 / _totalSupply;
        amount1 = liquidity * balance1 / _totalSupply;
        
        // 检查返还数量大于0
        require(amount0 > 0 && amount1 > 0, 'UniswapV2: INSUFFICIENT_LIQUIDITY_BURNED');
        
        // 销毁流动性代币
        _burn(address(this), liquidity);
        
        // 转移代币给用户
        _safeTransfer(_token0, to, amount0);
        _safeTransfer(_token1, to, amount1);
        
        // 更新余额
        balance0 = IERC20(_token0).balanceOf(address(this));
        balance1 = IERC20(_token1).balanceOf(address(this));
        
        // 更新储备量
        _update(balance0, balance1, _reserve0, _reserve1);
        
        // 更新kLast（如果开启协议费用）
        if (feeOn) kLast = uint256(reserve0) * reserve1;
        
        // 触发事件
        emit Burn(msg.sender, amount0, amount1, to);
    }

    /**
     * @dev 执行代币交换
     * @param amount0Out 输出的代币0数量
     * @param amount1Out 输出的代币1数量
     * @param to 代币接收者
     * @param data 回调数据（用于闪电贷）
     */
    function swap(uint256 amount0Out, uint256 amount1Out, address to, bytes calldata data) external nonReentrant {
        // 检查至少有一个输出大于0
        require(amount0Out > 0 || amount1Out > 0, 'UniswapV2: INSUFFICIENT_OUTPUT_AMOUNT');
        
        // 获取当前储备量
        (uint112 _reserve0, uint112 _reserve1,) = getReserves();
        
        // 检查输出数量不超过储备量
        require(amount0Out < _reserve0 && amount1Out < _reserve1, 'UniswapV2: INSUFFICIENT_LIQUIDITY');

        uint256 balance0;
        uint256 balance1;
        {
            // 避免堆栈太深错误
            address _token0 = token0;
            address _token1 = token1;
            
            // 检查接收者不是代币合约
            require(to != _token0 && to != _token1, 'UniswapV2: INVALID_TO');
            
            // 转移代币（乐观转移）
            if (amount0Out > 0) _safeTransfer(_token0, to, amount0Out);
            if (amount1Out > 0) _safeTransfer(_token1, to, amount1Out);
            
            // 如果有回调数据，执行回调（闪电贷）
            if (data.length > 0) IUniswapV2Callee(to).uniswapV2Call(msg.sender, amount0Out, amount1Out, data);
            
            // 获取交换后的余额
            balance0 = IERC20(_token0).balanceOf(address(this));
            balance1 = IERC20(_token1).balanceOf(address(this));
        }
        
        // 计算输入数量
        uint256 amount0In = balance0 > _reserve0 - amount0Out ? balance0 - (_reserve0 - amount0Out) : 0;
        uint256 amount1In = balance1 > _reserve1 - amount1Out ? balance1 - (_reserve1 - amount1Out) : 0;
        
        // 检查至少有一个输入大于0
        require(amount0In > 0 || amount1In > 0, 'UniswapV2: INSUFFICIENT_INPUT_AMOUNT');
        
        {
            // 检查恒定乘积公式（考虑0.3%手续费）
            // balance0Adjusted * balance1Adjusted >= reserve0 * reserve1 * 1000000
            uint256 balance0Adjusted = balance0 * 1000 - amount0In * 3;
            uint256 balance1Adjusted = balance1 * 1000 - amount1In * 3;
            require(balance0Adjusted * balance1Adjusted >= uint256(_reserve0) * _reserve1 * 1000000, 'UniswapV2: K');
        }

        // 更新储备量
        _update(balance0, balance1, _reserve0, _reserve1);
        
        // 触发事件
        emit Swap(msg.sender, amount0In, amount1In, amount0Out, amount1Out, to);
    }

    /**
     * @dev 强制余额匹配储备量
     * @param to 多余代币的接收者
     */
    function skim(address to) external nonReentrant {
        address _token0 = token0;
        address _token1 = token1;
        
        // 转移多余的代币
        _safeTransfer(_token0, to, IERC20(_token0).balanceOf(address(this)) - reserve0);
        _safeTransfer(_token1, to, IERC20(_token1).balanceOf(address(this)) - reserve1);
    }

    /**
     * @dev 强制储备量匹配余额
     */
    function sync() external nonReentrant {
        _update(IERC20(token0).balanceOf(address(this)), IERC20(token1).balanceOf(address(this)), reserve0, reserve1);
    }

    /**
     * @dev 计算平方根（巴比伦方法）
     * @param y 输入值
     * @return z 平方根
     */
    function sqrt(uint256 y) internal pure returns (uint256 z) {
        if (y > 3) {
            z = y;
            uint256 x = y / 2 + 1;
            while (x < z) {
                z = x;
                x = (y / x + x) / 2;
            }
        } else if (y != 0) {
            z = 1;
        }
    }

    /**
     * @dev 返回两个数中的较小值
     * @param x 第一个数
     * @param y 第二个数
     * @return 较小值
     */
    function min(uint256 x, uint256 y) internal pure returns (uint256) {
        return x < y ? x : y;
    }
}

/**
 * @dev 工厂合约接口
 */
interface IUniswapV2Factory {
    function feeTo() external view returns (address);
}

/**
 * @dev 回调接口（用于闪电贷）
 */
interface IUniswapV2Callee {
    function uniswapV2Call(address sender, uint256 amount0, uint256 amount1, bytes calldata data) external;
} 