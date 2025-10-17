// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Ownable} from "solady/auth/Ownable.sol";
import {ERC20} from "solady/tokens/ERC20.sol";
import {ReentrancyGuard} from "solady/utils/ReentrancyGuard.sol";
import {SafeTransferLib} from "solady/utils/SafeTransferLib.sol";
import {IPositionManager} from "@uniswap/v4-periphery/src/interfaces/IPositionManager.sol";
import {IAllowanceTransfer} from "permit2/src/interfaces/IAllowanceTransfer.sol";
import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {Actions} from "@uniswap/v4-periphery/src/libraries/Actions.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {IUniswapV4Router04} from "v4-router/interfaces/IUniswapV4Router04.sol";
import "./Interfaces.sol";

/// @title PunkStrategy - The Perpetual Punk Machine
/// @author TokenWorks (https://token.works/)
/// @notice 永动朋克机器 - 通过购买和出售 CryptoPunks 来持续销毁代币供应
/// @dev 继承 ERC20（代币功能）、Ownable（所有权管理）、ReentrancyGuard（重入保护）
contract PunkStrategy is ERC20, Ownable, ReentrancyGuard {
    /* ™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™                ™™™™™™™™™™™                ™™™™™™™™™™™ */
    /* ™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™               ™™™™™™™™™™™™™              ™™™™™™™™™™  */
    /* ™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™              ™™™™™™™™™™™™™              ™™™™™™™™™™™  */
    /* ™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™             ™™™™™™™™™™™™™™            ™™™™™™™™™™™   */
    /* ™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™            ™™™™™™™™™™™™™™™            ™™™™™™™™™™™   */
    /*                ™™™™™™™™™™™            ™™™™™™™™™™™           ™™™™™™™™™™™™™™™           ™™™™™™™™™™™    */
    /*                ™™™™™™™™™™™             ™™™™™™™™™™          ™™™™™™™™™™™™™™™™™          ™™™™™™™™™™™    */
    /*                ™™™™™™™™™™™             ™™™™™™™™™™          ™™™™™™™™™™™™™™™™™          ™™™™™™™™™™     */
    /*                ™™™™™™™™™™™              ™™™™™™™™™™        ™™™™™™™™™™™™™™™™™™™        ™™™™™™™™™™™     */
    /*                ™™™™™™™™™™™              ™™™™™™™™™™™       ™™™™™™™™™ ™™™™™™™™™       ™™™™™™™™™™™      */
    /*                ™™™™™™™™™™™               ™™™™™™™™™™      ™™™™™™™™™™ ™™™™™™™™™™      ™™™™™™™™™™™      */
    /*                ™™™™™™™™™™™               ™™™™™™™™™™      ™™™™™™™™™   ™™™™™™™™™      ™™™™™™™™™™       */
    /*                ™™™™™™™™™™™                ™™™™™™™™™™    ™™™™™™™™™™    ™™™™™™™™™    ™™™™™™™™™™        */
    /*                ™™™™™™™™™™™                 ™™™™™™™™™™   ™™™™™™™™™     ™™™™™™™™™™  ™™™™™™™™™™™        */
    /*                ™™™™™™™™™™™                 ™™™™™™™™™™  ™™™™™™™™™™     ™™™™™™™™™™  ™™™™™™™™™™         */
    /*                ™™™™™™™™™™™                  ™™™™™™™™™™™™™™™™™™™™       ™™™™™™™™™™™™™™™™™™™™          */
    /*                ™™™™™™™™™™™                   ™™™™™™™™™™™™™™™™™™         ™™™™™™™™™™™™™™™™™™           */
    /*                ™™™™™™™™™™™                   ™™™™™™™™™™™™™™™™™™         ™™™™™™™™™™™™™™™™™™           */
    /*                ™™™™™™™™™™™                    ™™™™™™™™™™™™™™™™           ™™™™™™™™™™™™™™™™            */
    /*                ™™™™™™™™™™™                     ™™™™™™™™™™™™™™             ™™™™™™™™™™™™™™             */
    /*                ™™™™™™™™™™™                     ™™™™™™™™™™™™™™             ™™™™™™™™™™™™™™             */
    /*                ™™™™™™™™™™™                      ™™™™™™™™™™™™               ™™™™™™™™™™™™              */


    /* ™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™ */
    /*                      CONSTANTS                      */
    /*                      不可变常量                      */
    /* ™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™ */
    
    IPositionManager private immutable posm;      // Uniswap V4 位置管理器
    IAllowanceTransfer private immutable permit2; // Permit2 授权合约
    IUniswapV4Router04 private immutable router;  // Uniswap V4 路由器

    address public hookAddress;                                                  // Hook 合约地址
    uint256 public constant MAX_SUPPLY = 1_000_000_000 * 1e18;                  // 最大供应量：10 亿代币
    address payable constant PUNKS = payable(0xb47e3cd837dDF8e4c57F05d70Ab865de6e193BBB); // CryptoPunks 合约地址
    address public constant DEADADDRESS = 0x000000000000000000000000000000000000dEaD;    // 代币销毁地址

    /* ™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™ */
    /*                   STATE VARIABLES                   */
    /*                   状态变量                          */
    /* ™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™ */

    bool public loadingLiquidity;        // 是否正在加载流动性（防止重入）
    uint256 public currentFees;          // 当前累积的交易手续费余额
    uint256 public reward;               // 调用机制函数的奖励金额
    uint256 public lastPunkSalePrice;    // 最后一次购买 Punk 的价格
    uint256 public priceMultiplier;      // Punk 转售价格乘数（基点制，1000 = 1.0x）

    /* ™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™ */
    /*                    CUSTOM EVENTS                    */
    /*                    自定义事件                        */
    /* ™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™ */

    event ProtocolFeesFromSales(uint256 ethFees); // 从 Punk 销售中获得的 ETH 数量

    /* ™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™ */
    /*                    CUSTOM ERRORS                    */
    /*                    自定义错误                        */
    /* ™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™ */

    error WrongEthAmount();              // 发送的 ETH 数量不正确
    error OnlyHook();                    // 只有 Hook 合约可以调用
    error PunkNotForSale();              // Punk 未公开出售或有购买限制
    error InsufficientContractBalance(); // 合约余额不足
    error NoSaleToProcess();             // 没有待处理的 Punk 销售
    error PunkNotOwned();                // 合约未拥有该 Punk
    error InvalidMultiplier();           // 无效的价格乘数
    error NoPunksBoughtYet();            // 尚未购买过任何 Punk

    /* ™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™ */
    /*                     CONSTRUCTOR                     */
    /*                     构造函数                         */
    /* ™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™ */
    /// @notice Initializes the contract with required addresses and permissions
    /// @notice 初始化合约，设置必需的地址和权限
    /// @param _owner Address that becomes the owner of the contract / 合约所有者地址
    /// @param _posm Uniswap V4 position manager address / Uniswap V4 位置管理器地址
    /// @param _permit2 Permit2 contract address / Permit2 合约地址
    /// @param _router Uniswap V4 router address / Uniswap V4 路由器地址
    constructor(
        address _owner,
        address _posm,
        address _permit2,
        address payable _router
    ) {
        // ✅ 只在部署时执行一次
        // ✅ Immutable 变量已设置（无法更改）
        permit2 = IAllowanceTransfer(_permit2);
        posm = IPositionManager(_posm);
        router = IUniswapV4Router04(_router);

        _initializeOwner(_owner);                    // 初始化所有者
        _mint(address(this), MAX_SUPPLY);            // 铸造全部代币到合约地址
        
        reward = 0.01 ether;                         // 设置默认奖励为 0.01 ETH
        priceMultiplier = 2000;                      // 设置默认价格乘数为 2.0x（2000 基点）
    }

    /// @notice Returns the name of the token
    /// @notice 返回代币名称
    /// @return The token name as a string / 代币名称字符串
    function name() public pure override returns (string memory)   { 
        return "PunkStrategy"; 
    }

    /// @notice Returns the symbol of the token
    /// @notice 返回代币符号
    /// @return The token symbol as a string / 代币符号字符串
    function symbol() public pure override returns (string memory) { 
        return "PNKSTR";     
    }

    /* ™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™ */
    /*                    ADMIN FUNCTIONS                  */
    /*                    管理员函数                        */
    /* ™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™ */

    /// @notice Loads initial liquidity into the pool and starts the game
    /// @notice 向池中加载初始流动性并启动协议
    /// @param _hook Address of the PunkStrategyHook contract / PunkStrategyHook 合约地址
    /// @dev Must send exactly 2 wei. Can only be called once by owner.
    /// @dev 必须发送精确的 2 wei。只能由 owner 调用一次。
    function loadLiquidity(address _hook) external payable onlyOwner {
        if (msg.value != 2 wei) revert WrongEthAmount();
        hookAddress = _hook;
        _loadLiquidity(_hook);
    }

    /// @notice Emergency function to withdraw ETH
    /// @notice 紧急提取 ETH 的函数
    /// @param _to Address to send ETH to / 接收 ETH 的地址
    /// @param _amount Amount of ETH to send / 发送的 ETH 数量
    /// @dev Only callable by owner / 仅 owner 可调用
    function transferEther(
        address _to,
        uint256 _amount
    ) external payable onlyOwner {
        SafeTransferLib.forceSafeTransferETH(_to, _amount);
    }

    /// @notice Updates the reward amount for calling buyPunkAndRelist and processPunkSale
    /// @notice 更新调用 buyPunkAndRelist 和 processPunkSale 的奖励金额
    /// @param _newReward New reward amount in wei / 新的奖励金额（wei）
    /// @dev Only callable by owner / 仅 owner 可调用
    function setReward(uint256 _newReward) external onlyOwner {
        reward = _newReward;
    }

    /// @notice Updates the price multiplier for relisting punks
    /// @notice 更新 Punk 重新挂单的价格乘数
    /// @param _newMultiplier New multiplier in basis points (1100 = 1.1x, 10000 = 10.0x)
    /// @param _newMultiplier 新的乘数（基点制：1100 = 1.1x, 10000 = 10.0x）
    /// @dev Only callable by owner. Must be between 1.1x (1100) and 10.0x (10000)
    /// @dev 仅 owner 可调用。必须在 1.1x (1100) 到 10.0x (10000) 之间
    function setPriceMultiplier(uint256 _newMultiplier) external onlyOwner {
        if (_newMultiplier < 1100 || _newMultiplier > 10000) revert InvalidMultiplier();
        priceMultiplier = _newMultiplier;
    }

    /* ™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™ */
    /*                 MECHANISM FUNCTIONS                 */
    /*                 核心机制函数                         */
    /* ™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™ */

    /// @notice Allows the hook (or the Owner) to deposit trading fees into the contract
    /// @notice 允许 hook（或 Owner）向合约存入交易手续费
    /// @dev Only callable by the hook contract or owner
    /// @dev 仅 hook 合约或 owner 可调用
    /// @dev Fees are added to currentFees balance
    /// @dev 手续费会累积到 currentFees 余额中
    function addFees() external payable {
        if (msg.sender != hookAddress && msg.sender != owner()) revert OnlyHook();
        currentFees += msg.value;
    }

    /// @notice Buys a punk from the market and relists it, paying a reward to the caller
    /// @notice 从市场购买 Punk 并重新挂单，向调用者支付奖励
    /// @param punkId The ID of the punk to buy and relist / 要购买和重新挂单的 Punk ID
    /// @dev Requires the punk to be for sale to anyone and sufficient fees (price + reward)
    /// @dev 要求 Punk 公开出售且有足够的费用（价格 + 奖励）
    /// 
    /// 【函数详解】
    /// 这是协议的核心执行函数之一，负责从 CryptoPunks 市场购买 Punk 并以更高价格转售。
    /// 
    /// 【调用者激励】
    /// - 任何人都可以调用此函数（external）
    /// - 成功调用者将获得 reward（默认 0.01 ETH）奖励
    /// - Bot 运营者需要链下监控 CryptoPunks 市场，选择最优 Punk 进行购买
    /// 
    /// 【资金来源】
    /// - 使用 currentFees（从 Uniswap 交易中累积的手续费）支付 Punk 价格和奖励
    /// - 不使用合约的其他 ETH 余额
    /// 
    /// 【竞争机制】
    /// - 如果多个 Bot 同时调用，Gas 价格高者优先
    /// - 一旦某个交易成功，其他交易会因为 Punk 状态改变而失败
    /// - 失败的调用者损失 Gas 费用但不获得奖励
    /// 
    /// 【安全保护】
    /// - nonReentrant：防止重入攻击
    /// - 多重状态检查：确保 Punk 公开出售、资金充足、所有权转移成功
    function buyPunkAndRelist(uint256 punkId) external nonReentrant returns (uint256) {
        /* ========== 步骤 1: 获取 CryptoPunks 合约实例 ========== */
        // 连接到官方 CryptoPunks 合约（0xb47e...）
        IPunks punksContract = IPunks(PUNKS);
        
        /* ========== 步骤 2: 查询 Punk 的出售状态 ========== */
        // 从 CryptoPunks 合约读取 Punk 的挂单信息
        // 返回值：
        // - isForSale: 是否挂单出售
        // - punkIndex: Punk ID（忽略）
        // - seller: 卖家地址（忽略）
        // - minValue: 要价（购买价格）
        // - onlySellTo: 指定买家地址（如果为 0 则公开出售）
        (bool isForSale, , , uint256 minValue, address onlySellTo) = punksContract.punksOfferedForSale(punkId);
        
        /* ========== 步骤 3: 验证 Punk 是否可购买 ========== */
        // 检查 1: Punk 必须处于出售状态
        // 如果 isForSale = false，说明 Punk 未挂单或已被买走
        if (!isForSale) revert PunkNotForSale();
        
        // 检查 2: Punk 必须公开出售（不能指定买家）
        // 如果 onlySellTo != address(0)，说明卖家只允许特定地址购买
        // 这种情况下本合约无法购买，因此拒绝执行
        if (onlySellTo != address(0)) revert PunkNotForSale();
        
        /* ========== 步骤 4: 计算总成本 ========== */
        // totalRequired = Punk 价格 + Bot 奖励
        // 示例：如果 Punk 价格 10 ETH，奖励 0.01 ETH
        //       则 totalRequired = 10.01 ETH
        uint256 totalRequired = minValue + reward;
        
        /* ========== 步骤 5: 检查资金是否充足 ========== */
        // currentFees 是从 Uniswap 交易手续费累积的 ETH
        // 必须有足够的余额支付 Punk 价格和 Bot 奖励
        // 
        // 【多 Bot 竞争关键点】
        // 如果多个 Bot 同时调用：
        // - Bot A 先执行 → 扣除 currentFees
        // - Bot B 后执行 → 检查时 currentFees 已减少，可能失败
        if (currentFees < totalRequired) revert InsufficientContractBalance();
        
        /* ========== 步骤 6: 购买 Punk ========== */
        // 调用 CryptoPunks 合约的 buyPunk 函数
        // {value: minValue} 发送 ETH 给卖家
        // 
        // 【原子性保证】
        // 此操作会立即改变 Punk 的所有权状态：
        // - owner: 卖家地址 → 本合约地址
        // - isForSale: true → false
        // 
        // 【多 Bot 竞争关键点】
        // 一旦此步骤成功，其他 Bot 的交易在步骤 2 就会失败
        // 因为 isForSale 已变为 false
        punksContract.buyPunk{value: minValue}(punkId);

        /* ========== 步骤 7: 验证所有权转移 ========== */
        // 双重检查确保本合约确实拥有了该 Punk
        // 这是一个安全措施，防止 CryptoPunks 合约的异常行为
        if (punksContract.punkIndexToAddress(punkId) != address(this)) revert PunkNotOwned();
        
        /* ========== 步骤 8: 重新挂单出售 ========== */
        // 以更高价格转售 Punk
        // 新价格 = 购买价格 × priceMultiplier / 1000
        // 
        // 示例：如果 priceMultiplier = 1200（1.2x）
        //       购买价格 = 10 ETH
        //       转售价格 = 10 × 1200 / 1000 = 12 ETH
        // 
        // 【经济模型】
        // - 价格上涨激励：买家需要支付溢价才能获得 Punk
        // - 协议收益：12 ETH - 10 ETH = 2 ETH 利润（扣除奖励后）
        // - 利润用途：全部用于在步骤 processPunkSale() 中购买并销毁 PNKSTR 代币
        punksContract.offerPunkForSale(punkId, minValue * priceMultiplier / 1000);
        
        /* ========== 步骤 9: 支付 Bot 奖励 ========== */
        // 立即向调用者发送奖励（默认 0.01 ETH）
        // 使用 forceSafeTransferETH 确保转账成功
        // 
        // 【激励机制】
        // - 成功调用者获得固定奖励
        // - 失败调用者损失 Gas 费（约 0.002-0.01 ETH）
        // - 这鼓励 Bot 使用更高 Gas 价格抢先执行
        SafeTransferLib.forceSafeTransferETH(msg.sender, reward);
        
        /* ========== 步骤 10: 扣除费用 ========== */
        // 从 currentFees 中减去花费的总金额
        // currentFees -= (Punk 价格 + Bot 奖励)
        // 
        // 【状态同步】
        // 这个扣除操作会影响后续的交易：
        // - 如果 currentFees 降低过多，后续的 buyPunkAndRelist 调用可能失败
        // - 这是自然的资金管理机制，防止过度支出
        currentFees -= totalRequired;

        /* ========== 步骤 11: 更新 Hook 状态（仅首次）========== */
        // 如果这是协议的第一次 Punk 购买，通知 Hook 合约
        // lastPunkSalePrice == 0 表示从未购买过 Punk
        // 
        // 【Hook 同步】
        // punksAreAccumulating() 会触发 Hook 合约：
        // - 开始收取交易手续费（进入 "囤积" 阶段）
        // - 费用将累积到 currentFees，为下次购买做准备
        if (lastPunkSalePrice == 0) {
            IPunkStrategyHook(hookAddress).punksAreAccumulating();
        }

        /* ========== 步骤 12: 记录购买价格 ========== */
        // 保存本次购买的 Punk 价格
        // 这个值用于 processPunkSale() 函数验证销售金额
        // 
        // 【用途】
        // 当 Punk 被卖出时，合约会收到 ETH
        // processPunkSale() 会检查收到的 ETH 是否 > lastPunkSalePrice
        // 以确认这是一次真实的 Punk 销售
        lastPunkSalePrice = minValue;

        /* ========== 返回值 ========== */
        // 返回购买价格，供链下监控使用
        return lastPunkSalePrice;
        
        /* ========== 最终结果 ========== */
        // ✅ Punk 已购买并转移到本合约
        // ✅ Punk 已重新挂单，价格提高 20%（或配置的乘数）
        // ✅ Bot 获得 0.01 ETH 奖励
        // ✅ currentFees 减少（Punk 价格 + 奖励）
        // ✅ 如果是首次购买，Hook 开始收费
        // ✅ 等待下一个买家购买转售的 Punk
    }

    /// @notice Processes a punk sale by checking for new ETH, rewarding caller, and burning tokens
    /// @notice 处理 Punk 销售，检查新的 ETH，奖励调用者，并销毁代币
    /// @dev Verifies excess ETH above currentFees matches a punk sale, rewards caller, burns tokens with remaining ETH
    /// @dev 验证超出 currentFees 的 ETH 是否匹配 Punk 销售，奖励调用者，用剩余 ETH 销毁代币
    /// @return The amount of ETH processed from the sale / 从销售中处理的 ETH 数量
    /// 
    /// 【函数详解】
    /// 这是协议的另一个核心执行函数，负责处理 Punk 转售后的收益。
    /// 
    /// 【触发时机】
    /// - 当有买家从本合约购买 Punk 时，CryptoPunks 会将 ETH 发送到本合约
    /// - 合约的 ETH 余额会增加（address(this).balance 上升）
    /// - Bot 检测到余额变化后，调用此函数处理收益
    /// 
    /// 【资金流向】
    /// 1. 买家支付的 ETH → 本合约
    /// 2. 扣除 Bot 奖励（0.01 ETH）
    /// 3. 剩余 ETH 用于在 Uniswap 买入 PNKSTR 代币
    /// 4. 买入的代币发送到死亡地址（0x...dEaD），永久销毁
    /// 
    /// 【通缩机制】
    /// 每次 Punk 销售都会减少 PNKSTR 的流通供应量，推动代币价格上涨
    /// 
    /// 【Hook 同步】
    /// 处理完成后，Hook 进入 48 小时冷却期，暂停收取交易手续费
    function processPunkSale() external nonReentrant returns (uint256) {
        /* ========== 步骤 1: 检查协议状态 ========== */
        // 验证协议是否已经购买过至少一个 Punk
        // lastPunkSalePrice = 0 表示从未调用过 buyPunkAndRelist()
        // 
        // 【为什么需要这个检查？】
        // - 如果从未购买 Punk，就不可能有转售收益
        // - 防止误触发或恶意调用
        if (lastPunkSalePrice == 0) revert NoPunksBoughtYet();

        /* ========== 步骤 2: 计算超额 ETH ========== */
        // 合约的总 ETH 余额包含两部分：
        // 1. currentFees: 从 Uniswap 手续费累积的 ETH（用于购买 Punk）
        // 2. Punk 销售收益: 买家支付的 ETH（新增加的部分）
        // 
        // excessEth = 总余额 - currentFees
        // 即：销售收益 = 总余额中超出 currentFees 的部分
        // 
        // 【示例完整流程】
        // T0: currentFees = 50 ETH，合约余额 = 50 ETH
        // 
        // T1: Bot 调用 buyPunkAndRelist()，用 10 ETH 买入 Punk
        //     - 支付 10 ETH 给 CryptoPunks 合约
        //     - currentFees -= 10.01 (包含 reward)
        //     - currentFees = 39.99 ETH
        //     - 合约余额 = 39.99 ETH（减少了 10.01 ETH）
        // 
        // T2: 买家从本合约购买 Punk，支付 12 ETH
        //     - CryptoPunks 将 12 ETH 转入本合约
        //     - currentFees 保持不变 = 39.99 ETH
        //     - 合约余额 = 39.99 + 12 = 51.99 ETH
        // 
        // T3: Bot 调用 processPunkSale()
        //     - excessEth = 51.99 - 39.99 = 12 ETH ✅
        //     - 这 12 ETH 就是 Punk 转售的收益
        uint256 excessEth = address(this).balance - currentFees;
        
        /* ========== 步骤 3: 验证是否为真实的 Punk 销售 ========== */
        // 销售价格必须大于上次购买价格
        // 这个检查确保：
        // 1. 确实有 Punk 被卖出（否则余额不会增加这么多）
        // 2. 防止误触发（比如有人直接向合约转 ETH）
        // 
        // 【示例验证】
        // - lastPunkSalePrice = 10 ETH（我们以 10 ETH 买入）
        // - priceMultiplier = 1200（转售价 = 10 × 1.2 = 12 ETH）
        // - excessEth = 12 ETH > 10 ETH ✅ 验证通过
        // 
        // 【失败场景】
        // - 如果只收到 5 ETH，说明不是完整的 Punk 销售
        // - 可能是有人随意向合约转账，拒绝处理
        if (excessEth <= lastPunkSalePrice) revert NoSaleToProcess();
        
        /* ========== 步骤 4: 计算用于销毁的金额 ========== */
        // 从销售收益中扣除 Bot 奖励
        // 剩余的 ETH 全部用于购买并销毁代币
        // 
        // 【示例计算】
        // - excessEth = 12 ETH（销售收益）
        // - reward = 0.01 ETH（Bot 奖励）
        // - burnAmount = 12 - 0.01 = 11.99 ETH
        // 
        // 【通缩效果】
        // 11.99 ETH 将在 Uniswap 购买 PNKSTR 代币
        // 购买的代币发送到 0x...dEaD 地址，永久锁定
        // 这减少了流通供应量，理论上推动价格上涨
        uint256 burnAmount = excessEth - reward;
        
        /* ========== 步骤 5: 购买并销毁代币 ========== */
        // 调用内部函数 _buyAndBurnTokens()
        // 
        // 【内部流程】（见 _buyAndBurnTokens 函数）
        // 1. 在 Uniswap V4 池中用 ETH 交换 PNKSTR
        // 2. 交换得到的代币直接发送到死亡地址（DEADADDRESS）
        // 3. 死亡地址的代币永远无法使用，等同于销毁
        // 
        // 【价格影响】
        // - 在 Uniswap 买入代币 → 池中 ETH 增加，代币减少
        // - 导致代币价格上涨（AMM 定价机制）
        // - 同时流通供应量永久减少（代币被销毁）
        _buyAndBurnTokens(burnAmount);

        /* ========== 步骤 6: 设置 Hook 冷却期 ========== */
        // 通知 Hook 合约进入 48 小时冷却期
        // 
        // 【冷却机制】
        // - Hook 在冷却期内不收取交易手续费
        // - 给市场时间消化 Punk 销售事件
        // - 防止费用累积过快导致流动性问题
        // 
        // 【Hook 状态变化】
        // feeCooldown() 会在 PunkStrategyHook 合约中：
        // 1. 设置 lastSaleTimestamp = block.timestamp（记录销售时间）
        // 2. beforeSwap() 会检查冷却期，暂时返回 0 手续费
        // 3. 48 小时后，自动恢复收费
        IPunkStrategyHook(hookAddress).feeCooldown();
        
        /* ========== 步骤 7: 支付 Bot 奖励 ========== */
        // 向调用者发送奖励（默认 0.01 ETH）
        // 使用 forceSafeTransferETH 确保转账成功
        // 
        // 【原子性保证】
        // ⚠️ 重要：整个函数的所有操作是原子性的
        // ✅ 如果奖励发送失败 → 整个交易回滚（包括步骤 5 的代币销毁）
        // ✅ 不存在"部分成功"的情况 → 要么全部成功，要么全部失败
        // 
        // 【支付顺序设计】
        // 奖励放在销毁之后的原因：
        // 1. 逻辑清晰：主要功能（销毁）优先执行
        // 2. 调试友好：如果失败在奖励阶段，更容易定位问题（通常是 ETH 余额不足）
        // 3. 但无论如何，由于原子性，任何步骤失败都会导致全部回滚
        // 
        // 【Bot 激励】
        // - 成功调用者获得 0.01 ETH
        // - 鼓励 Bot 及时处理 Punk 销售
        // - 多个 Bot 竞争，Gas 高者优先
        SafeTransferLib.forceSafeTransferETH(msg.sender, reward);
        
        /* ========== 步骤 8: 触发事件 ========== */
        // 记录销售事件，方便链下监控和分析
        // excessEth = 销售收益总额（包含奖励部分）
        emit ProtocolFeesFromSales(excessEth);
        
        /* ========== 返回值 ========== */
        // 返回处理的 ETH 总额，供链下系统使用
        return excessEth;
        
        /* ========== 最终结果 ========== */
        // ✅ Punk 销售收益已处理
        // ✅ 11.99 ETH 用于购买 PNKSTR 代币
        // ✅ 购买的代币已发送到死亡地址（永久销毁）
        // ✅ Bot 获得 0.01 ETH 奖励
        // ✅ Hook 进入 48 小时冷却期（暂停收费）
        // ✅ PNKSTR 流通供应量减少
        // ✅ 代币价格在 Uniswap 上涨（买入压力）
        // 
        // 【完整循环】
        // 1. Uniswap 交易手续费 → currentFees 累积
        // 2. Bot 调用 buyPunkAndRelist() → 购买 Punk
        // 3. Punk 转售给买家 → 收到更多 ETH
        // 4. Bot 调用 processPunkSale() → 销毁代币
        // 5. 48 小时后 Hook 恢复收费 → 回到步骤 1
        // 
        // 【永动机制】
        // 只要 Uniswap 池有交易量，这个循环就会持续运行
        // 不断购买和销售 Punk，持续销毁代币供应
    }

    /// @notice Checks if there is ETH from a punk sale
    /// @notice 检查是否有来自 Punk 销售的 ETH
    /// @dev Returns true if excess ETH is less than or equal to the last punk sale price
    /// @dev 如果超出的 ETH 大于最后的 Punk 销售价格，则返回 true
    /// @return bool True if there is insufficient ETH, false otherwise / 如果可以处理销售返回 true，否则返回 false
    function canProcessPunkSale() external view returns (bool) {
        uint256 excessEth = address(this).balance - currentFees;
        return excessEth > lastPunkSalePrice;
    }

    /* ™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™ */
    /*                  INTERNAL FUNCTIONS                 */
    /*                  内部函数                            */
    /* ™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™ */

    /// @notice Internal function to load liquidity into the Uniswap V4 pool
    /// @notice 向 Uniswap V4 池加载初始流动性的内部函数
    /// @param _hook Address of the PunkStrategyHook / Hook 合约地址
    /// @dev This function can only be called once during contract initialization
    /// @dev 此函数只能在合约初始化时调用一次
    function _loadLiquidity(address _hook) internal {
        // 设置加载状态标志，防止重入
        loadingLiquidity = true;

        /* ========== 步骤 1: 定义池的两种货币 ========== */
        // Create the pool with ETH (currency0) and TOKEN (currency1)
        // 创建交易池，使用 ETH (currency0) 和 PNKSTR (currency1)
        Currency currency0 = Currency.wrap(address(0));      // ETH（地址 0 代表原生 ETH）
        Currency currency1 = Currency.wrap(address(this));   // PNKSTR 代币（本合约地址）

        /* ========== 步骤 2: 配置池参数 ========== */
        uint24 lpFee = 0;                                    // LP 交易费用设置为 0（协议通过 Hook 收费）
        int24 tickSpacing = 60;                              // Tick 间距为 60（影响价格精度）

        /* ========== 步骤 3: 定义流动性数量 ========== */
        uint256 token0Amount = 1;                            // 1 wei ETH（几乎为 0）
        uint256 token1Amount = 1_000_000_000 * 10**18;      // 10 亿 PNKSTR 代币（全部供应量）

        /* ========== 步骤 4: 设置初始价格 ========== */
        // 初始价格计算：1 ETH = 100,000,000 PNKSTR
        // startingPrice 是 Uniswap V4 的 sqrtPriceX96 格式
        // sqrtPriceX96 = sqrt(price) * 2^96
        // 这里的值对应：1 ETH = 100,000,000 PNKSTR
        uint160 startingPrice = 501082896750095888663770159906816;

        /* ========== 步骤 5: 定义价格区间（全范围流动性）========== */
        int24 tickLower = TickMath.minUsableTick(tickSpacing); // 最小可用 tick（价格下限）
        int24 tickUpper = int24(175020);                       // 最大 tick（价格上限）
        // 注意：这是全范围流动性，意味着代币可以在任何价格交易

        /* ========== 步骤 6: 创建池密钥（PoolKey）========== */
        // PoolKey 是 Uniswap V4 池的唯一标识符
        PoolKey memory key = PoolKey(
            currency0,      // ETH
            currency1,      // PNKSTR
            lpFee,          // 费用（0）
            tickSpacing,    // Tick 间距（60）
            IHooks(_hook)   // Hook 合约地址
        );
        bytes memory hookData = new bytes(0);  // 空的 hook 数据

        /* ========== 步骤 7: 计算流动性数量 ========== */
        // Hardcoded from LiquidityAmounts.getLiquidityForAmounts
        // 从 LiquidityAmounts.getLiquidityForAmounts 预先计算的流动性值
        // 这个值是基于 token0Amount、token1Amount 和价格区间计算得出
        uint128 liquidity = 158372218983990412488087;

        /* ========== 步骤 8: 设置最大滑点保护 ========== */
        uint256 amount0Max = token0Amount + 1 wei;    // ETH 最大数量（1 + 1 = 2 wei）
        uint256 amount1Max = token1Amount + 1 wei;    // PNKSTR 最大数量（10亿 + 1）

        /* ========== 步骤 9: 生成铸造流动性的参数 ========== */
        // 调用辅助函数生成 Uniswap V4 需要的编码参数
        (bytes memory actions, bytes[] memory mintParams) =
            _mintLiquidityParams(
                key,           // 池密钥
                tickLower,     // 价格下限
                tickUpper,     // 价格上限
                liquidity,     // 流动性数量
                amount0Max,    // ETH 最大数量
                amount1Max,    // PNKSTR 最大数量
                address(this), // LP 代币接收者（本合约）
                hookData       // Hook 数据
            );

        /* ========== 步骤 10: 准备批量调用参数 ========== */
        bytes[] memory params = new bytes[](2);

        // 第一个调用：初始化池
        params[0] = abi.encodeWithSelector(
            posm.initializePool.selector,  // 函数选择器
            key,                           // 池密钥
            startingPrice,                 // 初始价格
            hookData                       // Hook 数据
        );

        // 第二个调用：添加流动性
        params[1] = abi.encodeWithSelector(
            posm.modifyLiquidities.selector,           // 函数选择器
            abi.encode(actions, mintParams),           // 铸造动作和参数
            block.timestamp + 60                       // 截止时间（60 秒后）
        );

        /* ========== 步骤 11: 授权和执行 ========== */
        uint256 valueToPass = amount0Max;  // 需要发送的 ETH 数量（2 wei）
        
        // 授权 PositionManager 使用本合约的代币
        permit2.approve(
            address(this),           // 代币所有者（本合约）
            address(posm),           // 被授权者（PositionManager）
            type(uint160).max,       // 授权数量（最大值）
            type(uint48).max         // 授权期限（最大值）
        );

        // 执行批量调用：初始化池 + 添加流动性
        // {value: valueToPass} 发送 2 wei ETH
        posm.multicall{value: valueToPass}(params);

        /* ========== 步骤 12: 完成加载 ========== */
        // 重置加载状态标志
        loadingLiquidity = false;
        
        /* ========== 最终结果 ========== */
        // ✅ Uniswap V4 池已创建
        // ✅ 初始价格：1 ETH = 100,000,000 PNKSTR
        // ✅ 流动性：1 wei ETH + 10 亿 PNKSTR
        // ✅ 价格区间：全范围（任何价格都可交易）
        // ✅ Hook 已关联（用于收取交易费用）
    }

    /// @notice Creates parameters for minting liquidity in Uniswap V4
    /// @notice 创建在 Uniswap V4 中铸造流动性的参数
    function _mintLiquidityParams(
        PoolKey memory poolKey,
        int24 _tickLower,
        int24 _tickUpper,
        uint256 liquidity,
        uint256 amount0Max,
        uint256 amount1Max,
        address recipient,
        bytes memory hookData
    ) internal pure returns (bytes memory, bytes[] memory) {
        bytes memory actions = abi.encodePacked(uint8(Actions.MINT_POSITION), uint8(Actions.SETTLE_PAIR));

        bytes[] memory params = new bytes[](2);
        params[0] = abi.encode(poolKey, _tickLower, _tickUpper, liquidity, amount0Max, amount1Max, recipient, hookData);
        params[1] = abi.encode(poolKey.currency0, poolKey.currency1);
        return (actions, params);
    }

    /// @notice Buys tokens with ETH and burns them by sending to dead address
    /// @notice 用 ETH 购买代币并发送到死亡地址进行销毁
    /// @param amountIn The amount of ETH to spend on tokens that will be burned / 用于购买将被销毁的代币的 ETH 数量
    function _buyAndBurnTokens(uint256 amountIn) internal {
        PoolKey memory key = PoolKey(
            Currency.wrap(address(0)),        // ETH
            Currency.wrap(address(this)),     // PNKSTR 代币
            0,                                // 无费用
            60,                               // Tick 间距
            IHooks(hookAddress)               // Hook 地址
        );

        // 用 ETH 交换代币，直接发送到死亡地址
        router.swapExactTokensForTokens{value: amountIn}(
            amountIn,           // 输入的 ETH 数量
            0,                  // 最小输出（无滑点保护）
            true,               // exactIn 模式
            key,                // 池信息
            "",                 // 无额外数据
            DEADADDRESS,        // 代币接收者（死亡地址）
            block.timestamp     // 截止时间
        );
    }

    /// @notice Allows the contract to receive ETH
    /// @notice 允许合约接收 ETH
    receive() external payable {}
}
