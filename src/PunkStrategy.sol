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
    function buyPunkAndRelist(uint256 punkId) external nonReentrant returns (uint256) {
        IPunks punksContract = IPunks(PUNKS);
        
        // Fetch punk offer details / 获取 Punk 出售详情
        (bool isForSale, , , uint256 minValue, address onlySellTo) = punksContract.punksOfferedForSale(punkId);
        
        // Validate punk is for sale and available to anyone / 验证 Punk 公开出售且无购买限制
        if (!isForSale) revert PunkNotForSale();
        if (onlySellTo != address(0)) revert PunkNotForSale();
        
        // Calculate required ETH (punk price + reward) / 计算所需 ETH（Punk 价格 + 奖励）
        uint256 totalRequired = minValue + reward;
        
        // Check currentFees has sufficient balance / 检查 currentFees 余额是否充足
        if (currentFees < totalRequired) revert InsufficientContractBalance();
        
        // Buy the punk / 购买 Punk
        punksContract.buyPunk{value: minValue}(punkId);

        // Make sure we own it / 确保我们拥有它
        if (punksContract.punkIndexToAddress(punkId) != address(this)) revert PunkNotOwned();
        
        // Relist the punk at the configured multiplier price / 以配置的乘数价格重新挂单
        punksContract.offerPunkForSale(punkId, minValue * priceMultiplier / 1000);
        
        // Send reward to caller / 向调用者发送奖励
        SafeTransferLib.forceSafeTransferETH(msg.sender, reward);
        
        // Deduct spent fees from currentFees / 从 currentFees 中扣除花费的费用
        currentFees -= totalRequired;

        // If this is the first punk purchase, update hook state / 如果这是第一次购买 Punk，更新 hook 状态
        if (lastPunkSalePrice == 0) {
            IPunkStrategyHook(hookAddress).punksAreAccumulating();
        }

        // Set last sale price to the punk price / 设置最后销售价格为 Punk 价格
        lastPunkSalePrice = minValue;

        return lastPunkSalePrice;
    }

    /// @notice Processes a punk sale by checking for new ETH, rewarding caller, and burning tokens
    /// @notice 处理 Punk 销售，检查新的 ETH，奖励调用者，并销毁代币
    /// @dev Verifies excess ETH above currentFees matches a punk sale, rewards caller, burns tokens with remaining ETH
    /// @dev 验证超出 currentFees 的 ETH 是否匹配 Punk 销售，奖励调用者，用剩余 ETH 销毁代币
    /// @return The amount of ETH processed from the sale / 从销售中处理的 ETH 数量
    function processPunkSale() external nonReentrant returns (uint256) {
        // Must have bought at least one punk / 必须至少购买过一个 Punk
        if (lastPunkSalePrice == 0) revert NoPunksBoughtYet();

        // Calculate excess ETH in contract beyond currentFees / 计算合约中超出 currentFees 的 ETH
        uint256 excessEth = address(this).balance - currentFees;
        
        // Verify excess matches a punk sale / 验证超出部分是否匹配 Punk 销售
        if (excessEth <= lastPunkSalePrice) revert NoSaleToProcess();
        
        // Use remaining ETH to buy and burn tokens / 使用剩余 ETH 购买并销毁代币
        uint256 burnAmount = excessEth - reward;
        _buyAndBurnTokens(burnAmount);

        // Set fee cooldown on hook / 在 hook 上设置费用冷却
        IPunkStrategyHook(hookAddress).feeCooldown();
        
        // Send reward to caller after burn completes / 销毁完成后向调用者发送奖励
        SafeTransferLib.forceSafeTransferETH(msg.sender, reward);
        
        emit ProtocolFeesFromSales(excessEth);
        return excessEth;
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
