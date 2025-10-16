// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {BaseHook} from "@uniswap/v4-core/src/BaseHook.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {BalanceDelta} from "@uniswap/v4-core/src/types/BalanceDelta.sol";
import {BeforeSwapDelta, BeforeSwapDeltaLibrary} from "@uniswap/v4-core/src/types/BeforeSwapDelta.sol";
import {SafeTransferLib} from "solady/utils/SafeTransferLib.sol";
import {Ownable} from "solady/auth/Ownable.sol";
import "./Interfaces.sol";

/// @title PunkStrategyHook - Uniswap V4 Hook for PunkStrategy Protocol
/// @author TokenWorks (https://token.works/)
/// @notice 拦截 Uniswap V4 交易并收取费用，支持 Punk 购买和销毁机制
/// @dev 继承 BaseHook（Uniswap V4 钩子基类）和 Ownable（所有权管理）
contract PunkStrategyHook is BaseHook, Ownable {
    
    /* ™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™ */
    /*                   STATE VARIABLES                   */
    /*                   状态变量                          */
    /* ™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™ */

    address public punkStrategy;           // PunkStrategy 合约地址
    address payable public teamAddress;    // 团队收益地址
    
    bool public punksAccumulating;         // 是否处于 Punk 累积阶段
    uint256 public feeCooldownEndTime;     // 费用冷却结束时间
    
    uint256 public swapFeePercent;         // 交易费用百分比（基点制，100 = 1%）
    uint256 public protocolFeeShare;       // 协议费用分成（基点制，8000 = 80%）
    uint256 public teamFeeShare;           // 团队费用分成（基点制，2000 = 20%）

    /* ™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™ */
    /*                    CUSTOM EVENTS                    */
    /*                    自定义事件                        */
    /* ™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™ */

    event SwapFeeCollected(uint256 protocolFee, uint256 teamFee);
    event PunksAccumulatingSet(bool status);
    event FeeCooldownSet(uint256 endTime);
    event FeeParametersUpdated(uint256 swapFeePercent, uint256 protocolShare, uint256 teamShare);

    /* ™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™ */
    /*                    CUSTOM ERRORS                    */
    /*                    自定义错误                        */
    /* ™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™ */

    error OnlyPunkStrategy();              // 只有 PunkStrategy 合约可以调用
    error InvalidFeeParameters();          // 无效的费用参数
    error ZeroAddress();                   // 零地址错误

    /* ™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™ */
    /*                     CONSTRUCTOR                     */
    /*                     构造函数                         */
    /* ™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™ */

    /// @notice Initializes the PunkStrategy Hook
    /// @notice 初始化 PunkStrategy Hook
    /// @param _poolManager Uniswap V4 PoolManager address / Uniswap V4 池管理器地址
    /// @param _owner Hook owner address / Hook 所有者地址
    /// @param _punkStrategy PunkStrategy contract address / PunkStrategy 合约地址
    /// @param _teamAddress Team fee recipient address / 团队费用接收地址
    constructor(
        IPoolManager _poolManager,
        address _owner,
        address _punkStrategy,
        address payable _teamAddress
    ) BaseHook(_poolManager) {
        if (_punkStrategy == address(0) || _teamAddress == address(0)) revert ZeroAddress();
        
        _initializeOwner(_owner);
        punkStrategy = _punkStrategy;
        teamAddress = _teamAddress;
        
        // 默认费用参数
        swapFeePercent = 100;        // 1% 交易费用
        protocolFeeShare = 8000;     // 80% 给协议
        teamFeeShare = 2000;         // 20% 给团队
        
        punksAccumulating = false;
        feeCooldownEndTime = 0;
    }

    /* ™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™ */
    /*                   HOOK PERMISSIONS                  */
    /*                   Hook 权限配置                      */
    /* ™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™ */

    /// @notice Returns the hook permissions
    /// @notice 返回 Hook 的权限配置
    /// @return Hooks.Permissions struct with enabled hooks / 启用的 Hook 权限结构
    function getHookPermissions() public pure override returns (Hooks.Permissions memory) {
        return Hooks.Permissions({
            beforeInitialize: true,      // 池初始化前
            afterInitialize: true,       // 池初始化后
            beforeAddLiquidity: true,    // 添加流动性前
            afterAddLiquidity: false,
            beforeRemoveLiquidity: true, // 移除流动性前
            afterRemoveLiquidity: false,
            beforeSwap: true,            // 交易前（最重要）
            afterSwap: true,             // 交易后
            beforeDonate: false,
            afterDonate: false,
            beforeSwapReturnDelta: false,
            afterSwapReturnDelta: false,
            afterAddLiquidityReturnDelta: false,
            afterRemoveLiquidityReturnDelta: false
        });
    }

    /* ™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™ */
    /*                   HOOK CALLBACKS                    */
    /*                   Hook 回调函数                      */
    /* ™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™ */

    /// @notice Called before pool initialization
    /// @notice 在池初始化前调用
    function beforeInitialize(
        address,
        PoolKey calldata key,
        uint160,
        bytes calldata
    ) external override returns (bytes4) {
        // 验证这是 PunkStrategy 的池
        // 可以在这里添加额外的验证逻辑
        return BaseHook.beforeInitialize.selector;
    }

    /// @notice Called after pool initialization
    /// @notice 在池初始化后调用
    function afterInitialize(
        address,
        PoolKey calldata,
        uint160,
        int24,
        bytes calldata
    ) external override returns (bytes4) {
        // 池初始化完成后的处理
        return BaseHook.afterInitialize.selector;
    }

    /// @notice Called before adding liquidity
    /// @notice 在添加流动性前调用
    function beforeAddLiquidity(
        address,
        PoolKey calldata,
        IPoolManager.ModifyLiquidityParams calldata,
        bytes calldata
    ) external override returns (bytes4) {
        // 可以在这里限制谁可以添加流动性
        return BaseHook.beforeAddLiquidity.selector;
    }

    /// @notice Called before removing liquidity
    /// @notice 在移除流动性前调用
    function beforeRemoveLiquidity(
        address,
        PoolKey calldata,
        IPoolManager.ModifyLiquidityParams calldata,
        bytes calldata
    ) external override returns (bytes4) {
        // 可以在这里限制流动性移除
        return BaseHook.beforeRemoveLiquidity.selector;
    }

    /// @notice Called before every swap - THIS IS WHERE FEES ARE COLLECTED
    /// @notice 在每次交易前调用 - 这里收取费用
    /// @dev This is the core function for fee collection
    /// @dev 这是费用收取的核心函数
    function beforeSwap(
        address,
        PoolKey calldata,
        IPoolManager.SwapParams calldata params,
        bytes calldata
    ) external override returns (bytes4, BeforeSwapDelta, uint24) {
        // 检查是否在费用冷却期
        if (block.timestamp < feeCooldownEndTime) {
            // 冷却期内不收费
            return (BaseHook.beforeSwap.selector, BeforeSwapDeltaLibrary.ZERO_DELTA, 0);
        }

        // 计算交易金额（取绝对值）
        uint256 swapAmount = params.amountSpecified < 0 
            ? uint256(-params.amountSpecified) 
            : uint256(params.amountSpecified);

        // 计算交易费用（1% 的交易金额）
        uint256 totalFee = (swapAmount * swapFeePercent) / 10000;

        if (totalFee > 0) {
            // 分配费用：80% 给协议，20% 给团队
            uint256 protocolFee = (totalFee * protocolFeeShare) / 10000;
            uint256 teamFee = (totalFee * teamFeeShare) / 10000;

            // 发送协议费用到 PunkStrategy
            if (protocolFee > 0) {
                IPunkStrategy(punkStrategy).addFees{value: protocolFee}();
            }

            // 发送团队费用
            if (teamFee > 0) {
                SafeTransferLib.forceSafeTransferETH(teamAddress, teamFee);
            }

            emit SwapFeeCollected(protocolFee, teamFee);
        }

        return (BaseHook.beforeSwap.selector, BeforeSwapDeltaLibrary.ZERO_DELTA, 0);
    }

    /// @notice Called after every swap
    /// @notice 在每次交易后调用
    function afterSwap(
        address,
        PoolKey calldata,
        IPoolManager.SwapParams calldata,
        BalanceDelta,
        bytes calldata
    ) external override returns (bytes4, int128) {
        // 交易后的处理（如果需要）
        return (BaseHook.afterSwap.selector, 0);
    }

    /* ™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™ */
    /*              PUNKSTRATEGY INTERFACE                 */
    /*              PunkStrategy 接口函数                   */
    /* ™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™ */

    /// @notice Called by PunkStrategy when it starts accumulating punks
    /// @notice 当 PunkStrategy 开始累积 Punk 时调用
    /// @dev Only callable by PunkStrategy contract
    /// @dev 仅 PunkStrategy 合约可调用
    function punksAreAccumulating() external {
        if (msg.sender != punkStrategy) revert OnlyPunkStrategy();
        punksAccumulating = true;
        emit PunksAccumulatingSet(true);
    }

    /// @notice Called by PunkStrategy to set fee cooldown period
    /// @notice PunkStrategy 调用以设置费用冷却期
    /// @dev Only callable by PunkStrategy contract
    /// @dev 仅 PunkStrategy 合约可调用
    /// @dev Sets 48 hour cooldown period where no fees are collected
    /// @dev 设置 48 小时冷却期，期间不收取费用
    function feeCooldown() external {
        if (msg.sender != punkStrategy) revert OnlyPunkStrategy();
        feeCooldownEndTime = block.timestamp + 48 hours;
        emit FeeCooldownSet(feeCooldownEndTime);
    }

    /* ™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™ */
    /*                   ADMIN FUNCTIONS                   */
    /*                   管理员函数                         */
    /* ™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™ */

    /// @notice Updates fee parameters
    /// @notice 更新费用参数
    /// @param _swapFeePercent New swap fee percentage in basis points / 新的交易费用百分比（基点）
    /// @param _protocolShare Protocol fee share in basis points / 协议费用分成（基点）
    /// @param _teamShare Team fee share in basis points / 团队费用分成（基点）
    /// @dev Only callable by owner. Total shares must equal 10000 (100%)
    /// @dev 仅 owner 可调用。总分成必须等于 10000（100%）
    function setFeeParameters(
        uint256 _swapFeePercent,
        uint256 _protocolShare,
        uint256 _teamShare
    ) external onlyOwner {
        if (_protocolShare + _teamShare != 10000) revert InvalidFeeParameters();
        if (_swapFeePercent > 1000) revert InvalidFeeParameters(); // 最大 10%
        
        swapFeePercent = _swapFeePercent;
        protocolFeeShare = _protocolShare;
        teamFeeShare = _teamShare;
        
        emit FeeParametersUpdated(_swapFeePercent, _protocolShare, _teamShare);
    }

    /// @notice Updates the team address
    /// @notice 更新团队地址
    /// @param _newTeamAddress New team fee recipient address / 新的团队费用接收地址
    /// @dev Only callable by owner / 仅 owner 可调用
    function setTeamAddress(address payable _newTeamAddress) external onlyOwner {
        if (_newTeamAddress == address(0)) revert ZeroAddress();
        teamAddress = _newTeamAddress;
    }

    /// @notice Updates the PunkStrategy contract address
    /// @notice 更新 PunkStrategy 合约地址
    /// @param _newPunkStrategy New PunkStrategy contract address / 新的 PunkStrategy 合约地址
    /// @dev Only callable by owner / 仅 owner 可调用
    function setPunkStrategy(address _newPunkStrategy) external onlyOwner {
        if (_newPunkStrategy == address(0)) revert ZeroAddress();
        punkStrategy = _newPunkStrategy;
    }

    /// @notice Manually reset punks accumulating status
    /// @notice 手动重置 Punk 累积状态
    /// @dev Only callable by owner / 仅 owner 可调用
    function resetPunksAccumulating() external onlyOwner {
        punksAccumulating = false;
        emit PunksAccumulatingSet(false);
    }

    /// @notice Manually reset fee cooldown
    /// @notice 手动重置费用冷却
    /// @dev Only callable by owner / 仅 owner 可调用
    function resetFeeCooldown() external onlyOwner {
        feeCooldownEndTime = 0;
        emit FeeCooldownSet(0);
    }

    /// @notice Emergency ETH withdrawal
    /// @notice 紧急提取 ETH
    /// @param _to Recipient address / 接收者地址
    /// @param _amount Amount to withdraw / 提取金额
    /// @dev Only callable by owner / 仅 owner 可调用
    function emergencyWithdraw(address payable _to, uint256 _amount) external onlyOwner {
        SafeTransferLib.forceSafeTransferETH(_to, _amount);
    }

    /* ™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™ */
    /*                    VIEW FUNCTIONS                   */
    /*                    查询函数                          */
    /* ™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™™ */

    /// @notice Check if fees are currently being collected
    /// @notice 检查当前是否正在收取费用
    /// @return bool True if fees are being collected, false if in cooldown
    /// @return bool 如果正在收费返回 true，冷却期返回 false
    function isCollectingFees() external view returns (bool) {
        return block.timestamp >= feeCooldownEndTime;
    }

    /// @notice Get time remaining in fee cooldown
    /// @notice 获取费用冷却剩余时间
    /// @return uint256 Seconds remaining in cooldown, 0 if not in cooldown
    /// @return uint256 冷却剩余秒数，如果不在冷却期返回 0
    function cooldownTimeRemaining() external view returns (uint256) {
        if (block.timestamp >= feeCooldownEndTime) {
            return 0;
        }
        return feeCooldownEndTime - block.timestamp;
    }

    /// @notice Allows the contract to receive ETH
    /// @notice 允许合约接收 ETH
    receive() external payable {}
}
