// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "@openzeppelin/contracts/token/ERC20/ERC20.sol";

/**
 * @title TestToken
 * @dev 测试用的ERC20代币合约
 * 用于在Uniswap协议中进行测试和演示
 */
contract TestToken is ERC20 {
    /**
     * @dev 构造函数创建测试代币
     * @param name 代币名称
     * @param symbol 代币符号
     * @param initialSupply 初始供应量
     */
    constructor(
        string memory name,
        string memory symbol,
        uint256 initialSupply
    ) ERC20(name, symbol) {
        // 将初始供应量铸造给部署者
        _mint(msg.sender, initialSupply * 10**decimals());
    }

    /**
     * @dev 铸造代币（仅用于测试）
     * @param to 接收者地址
     * @param amount 铸造数量
     */
    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }

    /**
     * @dev 销毁代币
     * @param amount 销毁数量
     */
    function burn(uint256 amount) external {
        _burn(msg.sender, amount);
    }
} 