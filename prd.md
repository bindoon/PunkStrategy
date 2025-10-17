# PunkStrategy 产品文档
https://www.punkstrategy.fun/



## 1. 项目概述

PunkStrategy 是一个基于 Uniswap V4 构建的创新 DeFi 协议，它将加密朋克（CryptoPunks）NFT 的买卖机制与代币经济模型相结合。该协议通过自动化交易和代币销毁机制，创造了一个自我维持、通缩的代币经济系统——"**The Perpetual Punk Machine™**"（永动朋克机器）。

### 1.1 协议核心机制

协议实现了一个完整的价值循环系统：

1. **代币发行**：协议发行 ERC20 代币 PNKSTR，总供应量 10 亿枚
2. **流动性启动**：在 Uniswap V4 创建 ETH/PNKSTR 交易池
3. **费用累积**：从 DEX 交易中收集 80% 的手续费
4. **Punk 套利**：使用累积费用购买市场上的 CryptoPunks
5. **价格加成**：以倍数价格（默认 2 倍）重新挂单出售
6. **代币销毁**：Punk 售出后，用收益在 DEX 购买并销毁 PNKSTR
7. **价值累积**：通过持续销毁，减少供应量，提升代币价值

### 1.2 经济模型亮点

- **零预留代币**：10 亿代币全部注入流动性池，团队无预留
- **去中心化运营**：任何人都可以触发 Punk 购买和销售处理机制
- **激励对齐**：触发机制的用户获得 ETH 奖励（默认 0.01 ETH）
- **通缩驱动**：每次 Punk 售出，都会销毁大量代币
- **资本效率**：利用交易费用进行 NFT 套利，创造额外价值

## 2. 核心组件

### 2.1 主要合约

- **`PunkStrategy.sol`**: 核心协议合约，包含所有主要逻辑
  - ERC20 代币实现（PNKSTR）
  - Punk 购买和转售机制
  - 代币销毁逻辑
  - 费用管理

- **`PunkStrategyHook.sol`**: Uniswap V4 Hook 合约
  - 交易拦截和费用收取
  - 费用分配（80% 协议 / 20% 团队）
  - 费用冷却期管理
  - 与 PunkStrategy 的状态同步

- **`Interfaces.sol`**: 定义了项目中使用的各种接口
  - `IPunks`: CryptoPunks 合约接口
  - `IPunkStrategyHook`: Hook 合约接口

### 2.2 外部依赖

- Uniswap V4 Core 和 Periphery 合约
- Solady 库（Ownable, ERC20, ReentrancyGuard, SafeTransferLib）
- Permit2 合约

## 3. 核心机制详解

### 3.1 初始化和流动性部署

**函数**：`loadLiquidity(address _hook)`

**流程**：
1. 合约部署时，10 亿 PNKSTR 代币全部铸造到合约地址
2. Owner 调用 `loadLiquidity` 并发送精确的 2 wei ETH
3. 系统在 Uniswap V4 创建 ETH/PNKSTR 池：
   - 初始价格：1 ETH = 100,000,000 PNKSTR
   - 添加流动性：1 wei ETH + 1,000,000,000 PNKSTR
   - 流动性范围：从最小 tick 到 175020
4. 关联 Hook 合约地址
5. 此操作只能执行一次，确保公平启动

**关键参数**：
```solidity
uint160 startingPrice = 501082896750095888663770159906816;
int24 tickLower = TickMath.minUsableTick(tickSpacing);
int24 tickUpper = 175020;
uint128 liquidity = 158372218983990412488087;
```

### 3.2 交易费用累积机制

#### 3.2.1 费用收取逻辑

**重要说明**：手续费不是全部交易金额，而是交易金额的一个百分比（类似交易税）。

**示例**：用户用 10 ETH 购买 PNKSTR
```
用户支付: 10 ETH
├─ 实际用于购买代币: 9.9 ETH (99%)
└─ 手续费: 0.1 ETH (1%)  ← Hook 收取的部分
    ├─ 协议收入 (80%): 0.08 ETH → PunkStrategy
    └─ 团队收入 (20%): 0.02 ETH → 团队地址
```

#### 3.2.2 Hook 合约实现

**函数**：`PunkStrategyHook.beforeSwap()`

**触发时机**：每次用户在 Uniswap V4 交易 PNKSTR 时自动触发

**详细流程**：

```mermaid
sequenceDiagram
    participant User as 用户
    participant UV4 as Uniswap V4
    participant Hook as PunkStrategyHook
    participant PS as PunkStrategy
    participant Team as 团队地址

    User->>UV4: swap(10 ETH → PNKSTR)
    UV4->>Hook: beforeSwap(params)
    
    Note over Hook: 1. 获取交易金额<br/>swapAmount = 10 ETH
    
    Note over Hook: 2. 计算手续费<br/>totalFee = 10 × 1% = 0.1 ETH
    
    Note over Hook: 3. 分配手续费<br/>protocolFee = 0.08 ETH<br/>teamFee = 0.02 ETH
    
    Hook->>PS: addFees() + 0.08 ETH
    PS->>PS: currentFees += 0.08 ETH
    
    Hook->>Team: transfer 0.02 ETH
    
    Note over UV4: 4. 继续交易<br/>实际交换 9.9 ETH
    
    UV4-->>User: 返回 PNKSTR
```

**代码实现**：

```solidity
// 在 PunkStrategyHook.sol 中
function beforeSwap(
    address,
    PoolKey calldata,
    IPoolManager.SwapParams calldata params,
    bytes calldata
) external override returns (bytes4, BeforeSwapDelta, uint24) {
    // 检查是否在费用冷却期
    if (block.timestamp < feeCooldownEndTime) {
        return (BaseHook.beforeSwap.selector, BeforeSwapDeltaLibrary.ZERO_DELTA, 0);
    }

    // 1. 获取交易金额（取绝对值）
    uint256 swapAmount = params.amountSpecified < 0 
        ? uint256(-params.amountSpecified) 
        : uint256(params.amountSpecified);
    // 示例: swapAmount = 10 ETH

    // 2. 计算手续费（1%）
    uint256 totalFee = (swapAmount * swapFeePercent) / 10000;
    // totalFee = 10 ETH * 100 / 10000 = 0.1 ETH

    if (totalFee > 0) {
        // 3. 分配手续费
        uint256 protocolFee = (totalFee * protocolFeeShare) / 10000;
        // protocolFee = 0.1 ETH * 8000 / 10000 = 0.08 ETH
        
        uint256 teamFee = (totalFee * teamFeeShare) / 10000;
        // teamFee = 0.1 ETH * 2000 / 10000 = 0.02 ETH

        // 4. 转账给 PunkStrategy
        if (protocolFee > 0) {
            IPunkStrategy(punkStrategy).addFees{value: protocolFee}();
        }

        // 5. 转账给团队
        if (teamFee > 0) {
            SafeTransferLib.forceSafeTransferETH(teamAddress, teamFee);
        }

        emit SwapFeeCollected(protocolFee, teamFee);
    }

    return (BaseHook.beforeSwap.selector, BeforeSwapDeltaLibrary.ZERO_DELTA, 0);
}
```

#### 3.2.3 PunkStrategy 接收函数

**函数**：`addFees()`

**触发方**：Hook 合约或 Owner

**实现**：
```solidity
function addFees() external payable {
    if (msg.sender != hookAddress && msg.sender != owner()) 
        revert OnlyHook();
    currentFees += msg.value;
}
```

#### 3.2.4 费用累积示例

**多次交易的累积效果**：

```javascript
// 初始状态
currentFees = 0 ETH

// 交易 1: 用户 A 用 10 ETH 购买 PNKSTR
手续费: 10 × 1% = 0.1 ETH
协议收入: 0.1 × 80% = 0.08 ETH
currentFees = 0 + 0.08 = 0.08 ETH

// 交易 2: 用户 B 用 5 ETH 购买 PNKSTR
手续费: 5 × 1% = 0.05 ETH
协议收入: 0.05 × 80% = 0.04 ETH
currentFees = 0.08 + 0.04 = 0.12 ETH

// 交易 3: 用户 C 用 20 ETH 出售 PNKSTR（获得 ETH）
手续费: 20 × 1% = 0.2 ETH
协议收入: 0.2 × 80% = 0.16 ETH
currentFees = 0.12 + 0.16 = 0.28 ETH

// ... 持续累积 ...

// 当 currentFees 达到足够金额（如 10 ETH）
// Bot 可以调用 buyPunkAndRelist() 购买 Punk
```

#### 3.2.5 费用参数配置

**可调整参数**（在 Hook 合约中）：

| 参数 | 默认值 | 说明 | 调整函数 |
|------|--------|------|----------|
| `swapFeePercent` | 100 (1%) | 交易手续费率 | `setFeeParameters()` |
| `protocolFeeShare` | 8000 (80%) | 协议分成比例 | `setFeeParameters()` |
| `teamFeeShare` | 2000 (20%) | 团队分成比例 | `setFeeParameters()` |

**调整示例**：
```solidity
// 将手续费率提高到 1.5%，协议分成提高到 85%
hook.setFeeParameters(
    150,   // 1.5% 手续费
    8500,  // 85% 给协议
    1500   // 15% 给团队
);
```

#### 3.2.6 与传统 DEX 对比

```
传统 Uniswap V2/V3:
├─ LP 手续费: 0.3% (归流动性提供者)
└─ 协议手续费: 0% (可选开启)

PunkStrategy (Uniswap V4 + Hook):
├─ LP 手续费: 0% (在 loadLiquidity 中设置 lpFee = 0)
└─ Hook 手续费: 1%
    ├─ 协议: 0.8% (用于购买 Punk 和销毁代币)
    └─ 团队: 0.2% (运营成本)
```

**优势**：
- ✅ 所有手续费都有明确用途（不是简单分给 LP）
- ✅ 协议费用直接用于代币销毁，增加持有者价值
- ✅ 透明的费用分配机制
- ✅ 可根据市场情况灵活调整

**费用分配流向**：
- 80% → PunkStrategy 合约（用于 Punk 购买）
- 20% → 团队地址（用于运营和开发）

### 3.3 Punk 自动购买和转售机制

**函数**：`buyPunkAndRelist(uint256 punkId)`

**调用方**：任何人（Bot 或普通用户）

**完整流程**：

```mermaid
sequenceDiagram
    participant Caller as 调用者
    participant PS as PunkStrategy
    participant PM as CryptoPunks Market
    participant Hook as PunkStrategy Hook

    Caller->>PS: buyPunkAndRelist(punkId)
    PS->>PM: punksOfferedForSale(punkId)
    PM-->>PS: (isForSale, minValue, onlySellTo)
    
    alt Punk 不可售或有限制
        PS-->>Caller: revert PunkNotForSale()
    end
    
    PS->>PS: 检查 currentFees >= minValue + reward
    
    alt 资金不足
        PS-->>Caller: revert InsufficientContractBalance()
    end
    
    PS->>PM: buyPunk{value: minValue}(punkId)
    PM-->>PS: 转移 Punk 所有权
    
    PS->>PS: 验证所有权
    
    alt 所有权验证失败
        PS-->>Caller: revert PunkNotOwned()
    end
    
    PS->>PM: offerPunkForSale(punkId, minValue * multiplier / 1000)
    PS->>PS: currentFees -= (minValue + reward)
    
    alt 首次购买
        PS->>Hook: punksAreAccumulating()
    end
    
    PS->>PS: lastPunkSalePrice = minValue
    PS->>Caller: 转账 reward ETH
    PS-->>Caller: return lastPunkSalePrice
```

**详细步骤**：

1. **验证 Punk 状态**
   - 检查 Punk 是否公开出售（`isForSale = true`）
   - 确认无购买限制（`onlySellTo = address(0)`）

2. **资金检查**
   - 计算所需总额：`totalRequired = minValue + reward`
   - 验证：`currentFees >= totalRequired`

3. **执行购买**
   - 调用 `buyPunk()` 以市场价购买
   - 验证合约成为 Punk 所有者

4. **重新挂单**
   - 新价格 = 购买价格 × 价格乘数（默认 2000 = 2.0x）
   - 调用 `offerPunkForSale()` 公开挂单

5. **状态更新**
   - 扣除费用：`currentFees -= totalRequired`
   - 记录价格：`lastPunkSalePrice = minValue`
   - 如果首次购买，通知 Hook 进入 Punk 累积状态

6. **奖励分配**
   - 向调用者发送 `reward` ETH（默认 0.01 ETH）

**关键变量**：
```solidity
uint256 public reward = 0.01 ether;           // 调用奖励
uint256 public priceMultiplier = 2000;        // 价格乘数（2.0x）
uint256 public lastPunkSalePrice;             // 最后购买价格
```

### 3.4 Punk 销售处理和代币销毁机制

**函数**：`processPunkSale()`

**调用方**：任何人（Bot 或普通用户）

**完整流程**：

```mermaid
sequenceDiagram
    participant Buyer as Punk 购买者
    participant PS as PunkStrategy
    participant PM as CryptoPunks Market
    participant Caller as 调用者
    participant UV4 as Uniswap V4
    participant Hook as Hook Contract

    Buyer->>PM: 购买 Punk（支付 ETH）
    PM->>PS: 转账 ETH（Punk 售价）
    
    Note over PS: ETH 余额增加
    
    Caller->>PS: processPunkSale()
    
    PS->>PS: 检查 lastPunkSalePrice > 0
    
    alt 未购买过 Punk
        PS-->>Caller: revert NoPunksBoughtYet()
    end
    
    PS->>PS: excessEth = balance - currentFees
    
    alt excessEth <= lastPunkSalePrice
        PS-->>Caller: revert NoSaleToProcess()
    end
    
    PS->>PS: burnAmount = excessEth - reward
    PS->>UV4: swapExactTokensForTokens<br/>{value: burnAmount}
    
    Note over UV4: 用 ETH 购买 PNKSTR
    
    UV4->>PS: 转账 PNKSTR 到 DEADADDRESS
    
    Note over PS: 代币被永久销毁
    
    PS->>Hook: feeCooldown()
    PS->>Caller: 转账 reward ETH
    PS-->>Caller: return excessEth
```

**详细步骤**：

1. **前置条件检查**
   ```solidity
   if (lastPunkSalePrice == 0) revert NoPunksBoughtYet();
   ```

2. **计算销售收益**
   ```solidity
   uint256 excessEth = address(this).balance - currentFees;
   ```
   - `address(this).balance`：合约总 ETH 余额
   - `currentFees`：累积的交易手续费
   - `excessEth`：超出部分即为 Punk 销售收益

3. **验证销售真实性**
   ```solidity
   if (excessEth <= lastPunkSalePrice) revert NoSaleToProcess();
   ```
   - 确保收益大于上次购买价格
   - 防止误触发或重复处理

4. **计算销毁金额**
   ```solidity
   uint256 burnAmount = excessEth - reward;
   ```
   - 预留奖励后，全部用于购买代币

5. **执行代币销毁**
   - 调用 Uniswap V4 Router 的 `swapExactTokensForTokens`
   - 用 ETH 购买 PNKSTR 代币
   - 直接将代币发送到死亡地址：`0x000000000000000000000000000000000000dEaD`
   - 代币永久退出流通

6. **后续操作**
   - 调用 Hook 的 `feeCooldown()` 防止短时间重复操作
   - 向调用者发送奖励
   - 触发事件：`ProtocolFeesFromSales(excessEth)`

**销毁机制说明**：
```solidity
function _buyAndBurnTokens(uint256 amountIn) internal {
    router.swapExactTokensForTokens{value: amountIn}(
        amountIn,        // ETH 数量
        0,               // 最小输出（无滑点保护）
        true,            // exactIn 模式
        key,             // 池子信息
        "",              // 无额外数据
        DEADADDRESS,     // 代币接收者（销毁地址）
        block.timestamp  // 截止时间
    );
}
```

### 3.5 状态查询函数

**函数**：`canProcessPunkSale() returns (bool)`

**作用**：检查是否有待处理的 Punk 销售

**实现**：
```solidity
function canProcessPunkSale() external view returns (bool) {
    uint256 excessEth = address(this).balance - currentFees;
    return excessEth > lastPunkSalePrice;
}
```

**用途**：
- Bot 可以定期查询此函数
- 当返回 `true` 时，表示可以调用 `processPunkSale()`
- 避免无效交易，节省 gas

## 图

# 图
## 用例图

```mermaid
%%{init: {'theme':'base', 'themeVariables': { 'fontSize':'16px'}}}%%
graph TB
    subgraph Actors["参与者"]
        Owner["Owner<br/>(合约所有者)"]
        Trader["Trader<br/>(交易者)"]
        Bot["Bot/User<br/>(机器人/用户)"]
        Buyer["Punk Buyer<br/>(Punk购买者)"]
    end

    subgraph System["PunkStrategy 系统"]
        Init["初始化流动性<br/>loadLiquidity()"]
        AddFees["累积交易费用<br/>addFees()"]
        BuyPunk["购买并转售Punk<br/>buyPunkAndRelist()"]
        ProcessSale["处理Punk销售<br/>processPunkSale()"]
        SetReward["设置奖励<br/>setReward()"]
        SetMultiplier["设置价格乘数<br/>setPriceMultiplier()"]
        Withdraw["提取ETH<br/>transferEther()"]
    end

    subgraph External["外部系统"]
        UV4["Uniswap V4<br/>(DEX)"]
        PunksMarket["CryptoPunks Market<br/>(NFT市场)"]
        Hook["PunkStrategy Hook<br/>(交易钩子)"]
    end

    %% Owner 用例
    Owner -->|1. 部署后初始化| Init
    Owner -->|管理| SetReward
    Owner -->|管理| SetMultiplier
    Owner -->|紧急操作| Withdraw

    %% Trader 用例
    Trader -->|在DEX交易| UV4
    UV4 -->|产生费用| Hook
    Hook -->|转移80%费用| AddFees

    %% Bot/User 用例
    Bot -->|触发购买| BuyPunk
    Bot -->|触发销毁| ProcessSale
    
    %% Punk Buyer 用例
    Buyer -->|购买转售Punk| PunksMarket
    
    %% 系统交互
    Init -.->|添加流动性| UV4
    BuyPunk -.->|购买Punk| PunksMarket
    BuyPunk -.->|重新挂单| PunksMarket
    ProcessSale -.->|购买代币| UV4
    ProcessSale -.->|销毁代币| System

    %% 样式
    classDef ownerClass fill:#ff6b6b,stroke:#c92a2a,stroke-width:2px,color:#fff
    classDef userClass fill:#4ecdc4,stroke:#0e918c,stroke-width:2px,color:#fff
    classDef systemClass fill:#95e1d3,stroke:#38ada9,stroke-width:2px
    classDef externalClass fill:#ffd93d,stroke:#f5b700,stroke-width:2px
    
    class Owner ownerClass
    class Trader,Bot,Buyer userClass
    class Init,AddFees,BuyPunk,ProcessSale,SetReward,SetMultiplier,Withdraw systemClass
    class UV4,PunksMarket,Hook externalClass
```


## 系统时序图

```mermaid
sequenceDiagram
    autonumber
    participant Owner as 👤 Owner
    participant Trader as 👥 Traders
    participant Bot as 🤖 Bot
    participant Buyer as 💰 Punk Buyer
    participant PS as 📜 PunkStrategy
    participant UV4 as 🦄 Uniswap V4
    participant PM as 🎭 CryptoPunks Market
    participant Hook as 🪝 Hook Contract
    participant Dead as ☠️ Dead Address

    rect rgb(240, 248, 255)
        Note over Owner,PS: 阶段 1: 初始化部署
        Owner->>PS: 部署合约(owner, posm, permit2, router)
        activate PS
        PS->>PS: 铸造 10 亿 PNKSTR 到合约
        PS-->>Owner: 部署成功
        deactivate PS
        
        Owner->>PS: loadLiquidity(hookAddress) {2 wei}
        activate PS
        PS->>UV4: 创建 ETH/PNKSTR 池
        PS->>UV4: 添加流动性 (1 wei ETH + 10亿 PNKSTR)
        PS->>PS: 设置 hookAddress
        PS-->>Owner: 初始化完成
        deactivate PS
    end

    rect rgb(240, 255, 240)
        Note over Trader,Hook: 阶段 2: 费用累积期
        loop 多次交易
            Trader->>UV4: 交易 PNKSTR
            UV4->>Hook: 收取手续费
            Hook->>Hook: 计算分配 (80% / 20%)
            Hook->>PS: addFees() {80% 的手续费}
            PS->>PS: currentFees += msg.value
        end
        Note over PS: currentFees = 10 ETH
    end

    rect rgb(255, 250, 240)
        Note over Bot,PM: 阶段 3: Punk 购买和转售
        Bot->>PM: 查询市场上的 Punk
        PM-->>Bot: Punk #7890 售价 8.5 ETH
        
        Bot->>PS: buyPunkAndRelist(7890)
        activate PS
        PS->>PM: punksOfferedForSale(7890)
        PM-->>PS: (isForSale=true, minValue=8.5 ETH, onlySellTo=0x0)
        PS->>PS: 检查 currentFees >= 8.5 + 0.01
        PS->>PM: buyPunk(7890) {8.5 ETH}
        PM->>PS: 转移 Punk #7890 所有权
        PS->>PM: offerPunkForSale(7890, 17 ETH)
        PS->>PS: currentFees -= 8.51 ETH
        PS->>PS: lastPunkSalePrice = 8.5 ETH
        PS->>Hook: punksAreAccumulating()
        PS->>Bot: 转账 0.01 ETH 奖励
        PS-->>Bot: 返回 8.5 ETH
        deactivate PS
        Note over PS: currentFees = 1.49 ETH
    end

    rect rgb(255, 240, 245)
        Note over Buyer,Dead: 阶段 4: Punk 销售和代币销毁
        Buyer->>PM: 购买 Punk #7890 {17 ETH}
        PM->>PS: 转账 17 ETH
        Note over PS: balance = 18.49 ETH<br/>currentFees = 1.49 ETH
        
        Bot->>PS: canProcessPunkSale()
        PS-->>Bot: true (excessEth = 17 > 8.5)
        
        Bot->>PS: processPunkSale()
        activate PS
        PS->>PS: excessEth = 18.49 - 1.49 = 17 ETH
        PS->>PS: 验证 17 > 8.5 (lastPunkSalePrice)
        PS->>PS: burnAmount = 17 - 0.01 = 16.99 ETH
        PS->>UV4: swapExactTokensForTokens {16.99 ETH}
        activate UV4
        UV4->>UV4: 计算可购买的 PNKSTR 数量
        UV4->>Dead: 转账 PNKSTR 代币 (如 1,000,000 枚)
        UV4-->>PS: Swap 完成
        deactivate UV4
        PS->>Hook: feeCooldown()
        PS->>Bot: 转账 0.01 ETH 奖励
        PS->>PS: emit ProtocolFeesFromSales(17 ETH)
        PS-->>Bot: 返回 17 ETH
        deactivate PS
        Note over Dead: 1,000,000 PNKSTR 永久销毁<br/>总供应量: 999,000,000
    end

    rect rgb(248, 248, 255)
        Note over PS,UV4: 阶段 5: 循环重复
        Note over Trader,Dead: 系统进入下一轮循环<br/>代币价格因通缩而上涨<br/>交易活跃度提升<br/>费用继续累积...
    end
```


### 资金流转图

```mermaid
graph LR
    subgraph Input["资金来源"]
        T[DEX 交易费<br/>100%]
    end
    
    subgraph Split["费用分配"]
        T -->|80%| P[PunkStrategy<br/>协议]
        T -->|20%| Team[团队地址]
    end
    
    subgraph Usage["资金使用"]
        P -->|累积| Fees[currentFees<br/>费用池]
        Fees -->|购买价格| Buy[购买 Punk]
        Fees -->|0.01 ETH| R1[奖励调用者]
        Buy -->|持有| Hold[持有 Punk]
        Hold -->|出售| Sell[Punk 售出]
        Sell -->|收益| Revenue[销售收益]
        Revenue -->|99%+| Burn[购买并销毁<br/>PNKSTR]
        Revenue -->|0.01 ETH| R2[奖励调用者]
    end
    
    subgraph Effect["经济效应"]
        Burn -->|减少供应| Supply[代币供应↓]
        Supply -->|提升价值| Value[代币价格↑]
        Value -->|增加市值| MC[市场价值]
    end
    
    style Input fill:#e1f5ff
    style Split fill:#fff3cd
    style Usage fill:#d4edda
    style Effect fill:#f8d7da
```

### 系统时序图

```mermaid
sequenceDiagram
    autonumber
    participant Owner as 👤 Owner
    participant Trader as 👥 Traders
    participant Bot as 🤖 Bot
    participant Buyer as 💰 Punk Buyer
    participant PS as 📜 PunkStrategy
    participant UV4 as 🦄 Uniswap V4
    participant PM as 🎭 CryptoPunks Market
    participant Hook as 🪝 Hook Contract
    participant Dead as ☠️ Dead Address

    rect rgb(240, 248, 255)
        Note over Owner,PS: 阶段 1: 初始化部署
        Owner->>PS: 部署合约(owner, posm, permit2, router)
        activate PS
        PS->>PS: 铸造 10 亿 PNKSTR 到合约
        PS-->>Owner: 部署成功
        deactivate PS
        
        Owner->>PS: loadLiquidity(hookAddress) {2 wei}
        activate PS
        PS->>UV4: 创建 ETH/PNKSTR 池
        PS->>UV4: 添加流动性 (1 wei ETH + 10亿 PNKSTR)
        PS->>PS: 设置 hookAddress
        PS-->>Owner: 初始化完成
        deactivate PS
    end

    rect rgb(240, 255, 240)
        Note over Trader,Hook: 阶段 2: 费用累积期
        loop 多次交易
            Trader->>UV4: 交易 PNKSTR
            UV4->>Hook: 收取手续费
            Hook->>Hook: 计算分配 (80% / 20%)
            Hook->>PS: addFees() {80% 的手续费}
            PS->>PS: currentFees += msg.value
        end
        Note over PS: currentFees = 10 ETH
    end

    rect rgb(255, 250, 240)
        Note over Bot,PM: 阶段 3: Punk 购买和转售
        Bot->>PM: 查询市场上的 Punk
        PM-->>Bot: Punk #7890 售价 8.5 ETH
        
        Bot->>PS: buyPunkAndRelist(7890)
        activate PS
        PS->>PM: punksOfferedForSale(7890)
        PM-->>PS: (isForSale=true, minValue=8.5 ETH, onlySellTo=0x0)
        PS->>PS: 检查 currentFees >= 8.5 + 0.01
        PS->>PM: buyPunk(7890) {8.5 ETH}
        PM->>PS: 转移 Punk #7890 所有权
        PS->>PM: offerPunkForSale(7890, 17 ETH)
        PS->>PS: currentFees -= 8.51 ETH
        PS->>PS: lastPunkSalePrice = 8.5 ETH
        PS->>Hook: punksAreAccumulating()
        PS->>Bot: 转账 0.01 ETH 奖励
        PS-->>Bot: 返回 8.5 ETH
        deactivate PS
        Note over PS: currentFees = 1.49 ETH
    end

    rect rgb(255, 240, 245)
        Note over Buyer,Dead: 阶段 4: Punk 销售和代币销毁
        Buyer->>PM: 购买 Punk #7890 {17 ETH}
        PM->>PS: 转账 17 ETH
        Note over PS: balance = 18.49 ETH<br/>currentFees = 1.49 ETH
        
        Bot->>PS: canProcessPunkSale()
        PS-->>Bot: true (excessEth = 17 > 8.5)
        
        Bot->>PS: processPunkSale()
        activate PS
        PS->>PS: excessEth = 18.49 - 1.49 = 17 ETH
        PS->>PS: 验证 17 > 8.5 (lastPunkSalePrice)
        PS->>PS: burnAmount = 17 - 0.01 = 16.99 ETH
        PS->>UV4: swapExactTokensForTokens {16.99 ETH}
        activate UV4
        UV4->>UV4: 计算可购买的 PNKSTR 数量
        UV4->>Dead: 转账 PNKSTR 代币 (如 1,000,000 枚)
        UV4-->>PS: Swap 完成
        deactivate UV4
        PS->>Hook: feeCooldown()
        PS->>Bot: 转账 0.01 ETH 奖励
        PS->>PS: emit ProtocolFeesFromSales(17 ETH)
        PS-->>Bot: 返回 17 ETH
        deactivate PS
        Note over Dead: 1,000,000 PNKSTR 永久销毁<br/>总供应量: 999,000,000
    end

    rect rgb(248, 248, 255)
        Note over PS,UV4: 阶段 5: 循环重复
        Note over Trader,Dead: 系统进入下一轮循环<br/>代币价格因通缩而上涨<br/>交易活跃度提升<br/>费用继续累积...
    end
```


### 合约依赖关系

```mermaid
graph TB
    subgraph External["外部依赖"]
        Solady[Solady<br/>- Ownable<br/>- ERC20<br/>- ReentrancyGuard<br/>- SafeTransferLib]
        UV4Core[Uniswap V4 Core<br/>- IHooks<br/>- Currency<br/>- PoolKey<br/>- TickMath]
        UV4Periph[Uniswap V4 Periphery<br/>- IPositionManager<br/>- Actions]
        UV4Router[Uniswap V4 Router<br/>- IUniswapV4Router04]
        Permit2[Permit2<br/>- IAllowanceTransfer]
    end
    
    subgraph Core["核心合约"]
        PS[PunkStrategy.sol<br/>- 主合约<br/>- ERC20 代币<br/>- Punk 交易逻辑]
        Interfaces[Interfaces.sol<br/>- IPunks<br/>- IPunkStrategyHook]
    end
    
    subgraph Hook["Hook 系统"]
        PSHook[PunkStrategyHook<br/>- 交易拦截<br/>- 费用收集<br/>- 状态管理]
    end
    
    Solady --> PS
    UV4Core --> PS
    UV4Periph --> PS
    UV4Router --> PS
    Permit2 --> PS
    Interfaces --> PS
    PS <--> PSHook
    UV4Core --> PSHook
    
    style PS fill:#4ecdc4,stroke:#0e918c,stroke-width:3px
    style PSHook fill:#95e1d3,stroke:#38ada9,stroke-width:2px
    style External fill:#fff3cd
    style Core fill:#e1f5ff
    style Hook fill:#f8d7da
```


### 状态机模型

```mermaid
stateDiagram-v2
    [*] --> Deployed: 部署合约
    Deployed --> Initialized: loadLiquidity()
    
    Initialized --> AccumulatingFees: addFees()
    AccumulatingFees --> AccumulatingFees: 持续累积
    
    AccumulatingFees --> BuyingPunk: buyPunkAndRelist()<br/>(fees >= punk price)
    BuyingPunk --> HoldingPunk: Punk 购买成功
    
    HoldingPunk --> AccumulatingFees: Punk 未售出<br/>继续累积费用
    HoldingPunk --> PunkSold: Punk 被购买
    
    PunkSold --> BurningTokens: processPunkSale()
    BurningTokens --> AccumulatingFees: 销毁完成<br/>进入下一轮
    
    note right of AccumulatingFees
        等待费用充足
        currentFees 增加
    end note
    
    note right of HoldingPunk
        Punk 挂单中
        等待买家
    end note
    
    note right of BurningTokens
        代币销毁
        供应量减少
        价格上涨
    end note
```

### 数据流图

```mermaid
flowchart LR
    subgraph Input["输入"]
        TradeFees[交易手续费]
        BuyCall[buyPunkAndRelist 调用]
        ProcessCall[processPunkSale 调用]
    end
    
    subgraph Storage["存储状态"]
        CurrentFees[(currentFees)]
        LastPrice[(lastPunkSalePrice)]
        Supply[(totalSupply)]
    end
    
    subgraph Logic["业务逻辑"]
        Validate{验证条件}
        BuyPunk[购买 Punk]
        Relist[重新挂单]
        CalcBurn[计算销毁量]
        Swap[DEX 交换]
        Burn[销毁代币]
    end
    
    subgraph Output["输出"]
        Reward1[Bot 奖励]
        Reward2[Bot 奖励]
        Event[事件日志]
    end
    
    TradeFees --> CurrentFees
    BuyCall --> Validate
    CurrentFees --> Validate
    Validate -->|通过| BuyPunk
    BuyPunk --> Relist
    Relist --> LastPrice
    BuyPunk --> Reward1
    
    ProcessCall --> CalcBurn
    CurrentFees --> CalcBurn
    CalcBurn --> Swap
    Swap --> Burn
    Burn --> Supply
    Burn --> Event
    Swap --> Reward2
    
    style Input fill:#e1f5ff
    style Storage fill:#fff3cd
    style Logic fill:#d4edda
    style Output fill:#f8d7da
```


## 6. Bot 竞争机制与经济学

### 6.1 多 Bot 竞争原理

#### 6.1.1 核心竞争机制

虽然 `buyPunkAndRelist()` 函数是 `external`（任何人都能调用），但由于区块链的**原子性**和**状态依赖**特性，在竞争场景下只有一个 Bot 能成功获得奖励。

**关键约束条件**：

```solidity
function buyPunkAndRelist(uint256 punkId) external nonReentrant returns (uint256) {
    // 🔑 状态检查点 1: Punk 是否还在出售？
    (bool isForSale, , , uint256 minValue, address onlySellTo) = 
        punksContract.punksOfferedForSale(punkId);
    if (!isForSale) revert PunkNotForSale();
    
    // 🔑 状态检查点 2: 费用是否充足？
    if (currentFees < totalRequired) revert InsufficientContractBalance();
    
    // 🔑 状态改变 1: 购买 Punk（改变 Punk 所有权）
    punksContract.buyPunk{value: minValue}(punkId);
    
    // 🔑 状态改变 2: 扣除费用
    currentFees -= totalRequired;
}
```

#### 6.1.2 竞争场景分析

**场景 1：多个 Bot 竞争同一个 Punk**

```mermaid
sequenceDiagram
    participant BotA as Bot A
    participant BotB as Bot B
    participant Mempool as 交易池
    participant Block as 区块
    participant PS as PunkStrategy
    participant Punks as CryptoPunks

    BotA->>Mempool: buyPunkAndRelist(1234)<br/>Gas: 50 gwei
    BotB->>Mempool: buyPunkAndRelist(1234)<br/>Gas: 100 gwei
    
    Note over Mempool: 验证者按 Gas 价格排序
    
    Mempool->>Block: Bot B 交易先打包<br/>(Gas 更高 ✅)
    
    Block->>PS: 执行 Bot B 的交易
    PS->>Punks: buyPunk(1234)
    Punks-->>PS: ✅ Punk #1234 所有权转移
    PS->>PS: currentFees -= totalRequired
    PS->>BotB: ✅ 奖励 0.01 ETH
    
    Note over Punks: Punk #1234 状态:<br/>owner = PunkStrategy<br/>isForSale = false
    
    Block->>PS: 执行 Bot A 的交易
    PS->>Punks: punksOfferedForSale(1234)
    Punks-->>PS: isForSale = false ❌
    PS-->>BotA: ❌ Revert: PunkNotForSale
    
    Note over BotA: 交易失败<br/>损失 Gas 费
```

**结果**：
- ✅ **Bot B**：成功获得 0.01 ETH 奖励
- ❌ **Bot A**：失败，损失 Gas 费（约 0.002-0.005 ETH）

**场景 2：多个 Bot 竞争不同的 Punk（费用充足）**

```javascript
// 初始状态
currentFees = 50 ETH
reward = 0.01 ETH

// Bot A 调用
buyPunkAndRelist(1234)  // Punk #1234: 10 ETH
需要: 10.01 ETH ✅

// Bot B 调用
buyPunkAndRelist(5678)  // Punk #5678: 15 ETH
需要: 15.01 ETH ✅

// 执行顺序（按 Gas 价格）
1. Bot B 先执行 → currentFees = 50 - 15.01 = 34.99 ETH
2. Bot A 后执行 → currentFees = 34.99 - 10.01 = 24.98 ETH

// 结果：两个 Bot 都成功！✅✅
```

**场景 3：多个 Bot 竞争但费用不足**

```mermaid
sequenceDiagram
    participant BotA as Bot A (10.01 ETH)
    participant BotB as Bot B (15.01 ETH)
    participant BotC as Bot C (8.01 ETH)
    participant Block as 区块
    participant PS as PunkStrategy

    Note over PS: currentFees = 20 ETH

    BotB->>Block: Gas: 100 gwei ⭐
    BotA->>Block: Gas: 50 gwei
    BotC->>Block: Gas: 30 gwei
    
    Note over Block: 排序: B → A → C

    Block->>PS: 执行 Bot B
    PS->>PS: 20 - 15.01 = 4.99 ETH
    PS-->>BotB: ✅ 成功

    Block->>PS: 执行 Bot A
    PS->>PS: 检查 4.99 >= 10.01? ❌
    PS-->>BotA: ❌ InsufficientContractBalance

    Block->>PS: 执行 Bot C
    PS->>PS: 检查 4.99 >= 8.01? ❌
    PS-->>BotC: ❌ InsufficientContractBalance
```

**结果**：只有 Bot B 成功，因为它的 Gas 价格最高且率先扣除了大部分费用。

### 6.2 竞争维度

#### 6.2.1 Gas 价格竞争

```javascript
// 三个 Bot 竞争同一个 Punk #1234

Bot A: {
    gasPrice: 50 gwei,
    gasCost: 0.002 ETH,
    priority: 3  // 最低
}

Bot B: {
    gasPrice: 100 gwei,
    gasCost: 0.006 ETH,
    priority: 1  // 最高 ✅ 优先打包
}

Bot C: {
    gasPrice: 75 gwei,
    gasCost: 0.004 ETH,
    priority: 2
}

// 结果：Bot B 最可能成功
```

#### 6.2.2 时间竞争

```javascript
// 如果 Gas 价格相同，按提交时间（Nonce）排序

Bot A: {
    timestamp: "10:00:00.100",
    nonce: 5,
    priority: 1  // 最早 ✅
}

Bot B: {
    timestamp: "10:00:00.150",
    nonce: 6,
    priority: 2
}
```

#### 6.2.3 状态依赖竞争

```javascript
// currentFees 的实时变化

T0: currentFees = 50 ETH

T1: Bot A 买入 10 ETH 的 Punk
    → currentFees = 40 ETH

T2: Bot B 买入 35 ETH 的 Punk
    → 检查: 40 >= 35.01? ✅
    → currentFees = 4.99 ETH

T3: Bot C 买入 8 ETH 的 Punk
    → 检查: 4.99 >= 8.01? ❌
    → 交易失败
```



## 7. 使用流程与最佳实践

### 7.1 部署和初始化流程

```mermaid
graph TB
    Start([开始]) --> Deploy[部署 PunkStrategy 合约]
    Deploy --> Params[传入参数:<br/>- owner 地址<br/>- posm 地址<br/>- permit2 地址<br/>- router 地址]
    Params --> Mint[自动铸造 10 亿 PNKSTR<br/>到合约地址]
    Mint --> SetDefaults[设置默认参数:<br/>- reward = 0.01 ETH<br/>- priceMultiplier = 2000]
    SetDefaults --> Load[Owner 调用 loadLiquidity<br/>发送 2 wei ETH]
    Load --> CreatePool[创建 Uniswap V4 池<br/>ETH/PNKSTR]
    CreatePool --> AddLiq[添加流动性:<br/>1 wei ETH + 10亿 PNKSTR]
    AddLiq --> SetHook[关联 Hook 合约]
    SetHook --> Ready([协议就绪])
    
    style Start fill:#e1f5ff
    style Ready fill:#d4edda
    style Deploy fill:#fff3cd
    style Load fill:#f8d7da
```

**代码示例**：
```javascript
// 1. 部署合约
const punkStrategy = await deploy("PunkStrategy", [
    ownerAddress,
    posmAddress,
    permit2Address,
    routerAddress
]);

// 2. 初始化流动性
await punkStrategy.loadLiquidity(hookAddress, { 
    value: ethers.utils.parseUnits("2", "wei") 
});

// 3. 验证初始化
const balance = await punkStrategy.balanceOf(punkStrategy.address);
console.log("Contract PNKSTR balance:", balance); // 应该接近 0（已添加流动性）
```

### 7.2 日常运营流程

**Bot 自动化脚本示例**：

```javascript
// 监控和触发 Punk 购买
async function monitorPunkMarket() {
    const punksContract = await ethers.getContractAt("IPunks", PUNKS_ADDRESS);
    const punkStrategy = await ethers.getContractAt("PunkStrategy", PS_ADDRESS);
    
    // 检查费用是否充足
    const currentFees = await punkStrategy.currentFees();
    const reward = await punkStrategy.reward();
    const minRequired = ethers.utils.parseEther("1"); // 至少 1 ETH
    
    if (currentFees.lt(minRequired)) {
        console.log("费用不足，等待累积...");
        return;
    }
    
    // 遍历在售的 Punks
    for (let punkId = 0; punkId < 10000; punkId++) {
        const offer = await punksContract.punksOfferedForSale(punkId);
        
        if (offer.isForSale && offer.onlySellTo === ethers.constants.AddressZero) {
            const totalRequired = offer.minValue.add(reward);
            
            if (currentFees.gte(totalRequired)) {
                console.log(`发现可购买 Punk #${punkId}，价格: ${ethers.utils.formatEther(offer.minValue)} ETH`);
                
                try {
                    const tx = await punkStrategy.buyPunkAndRelist(punkId);
                    await tx.wait();
                    console.log(`成功购买并转售 Punk #${punkId}`);
                    break; // 一次购买一个
                } catch (error) {
                    console.error(`购买失败: ${error.message}`);
                }
            }
        }
    }
}

// 监控和处理 Punk 销售
async function monitorPunkSales() {
    const punkStrategy = await ethers.getContractAt("PunkStrategy", PS_ADDRESS);
    
    const canProcess = await punkStrategy.canProcessPunkSale();
    
    if (canProcess) {
        console.log("检测到 Punk 销售，正在处理...");
        
        try {
            const tx = await punkStrategy.processPunkSale();
            const receipt = await tx.wait();
            
            // 解析事件获取销毁金额
            const event = receipt.events.find(e => e.event === "ProtocolFeesFromSales");
            const ethAmount = event.args[0];
            
            console.log(`成功处理销售，销毁了 ${ethers.utils.formatEther(ethAmount)} ETH 的代币`);
        } catch (error) {
            console.error(`处理失败: ${error.message}`);
        }
    }
}

// 定时执行
setInterval(monitorPunkMarket, 60000);  // 每分钟检查一次
setInterval(monitorPunkSales, 30000);   // 每30秒检查一次
```

### 7.3 管理操作指南

**调整价格乘数**：
```solidity
// 提高利润率到 3 倍
punkStrategy.setPriceMultiplier(3000);

// 降低到 1.5 倍（更快周转）
punkStrategy.setPriceMultiplier(1500);
```

**调整奖励机制**：
```solidity
// 提高奖励吸引更多 Bot
punkStrategy.setReward(0.05 ether);

// 降低奖励节省成本
punkStrategy.setReward(0.005 ether);
```

**紧急提取资金**：
```solidity
// 仅在紧急情况下使用
punkStrategy.transferEther(ownerAddress, amount);
```

### 7.4 最佳实践建议

**For Bot 运营者**：
1. ✅ 监控 gas 价格，在低 gas 时执行
2. ✅ 设置合理的 gas limit 避免失败
3. ✅ 使用 `canProcessPunkSale()` 预检查
4. ✅ 处理交易失败情况，避免重复调用
5. ✅ 记录日志便于分析收益

**For 协议管理者**：
1. ✅ 定期监控合约余额和代币供应量
2. ✅ 根据市场情况调整价格乘数
3. ✅ 观察 Punk 市场流动性
4. ✅ 评估奖励金额是否合理
5. ✅ 保持与社区沟通

**For 代币持有者**：
1. ✅ 理解通缩机制需要时间累积效果
2. ✅ 关注协议购买 Punk 的频率
3. ✅ 监控代币销毁数据
4. ✅ 参与社区治理（如有）
5. ✅ 分散风险，不要过度集中

## 8. 完整链路过程与案例分析

### 8.2 状态变化追踪

**时间线状态表**：

| 时间点 | 事件 | currentFees | lastPunkSalePrice | 总供应量 | 合约 ETH 余额 |
|--------|------|-------------|-------------------|----------|---------------|
| T0 | 部署合约 | 0 | 0 | 1,000,000,000 | 0 |
| T1 | 初始化流动性 | 0 | 0 | ~1,000,000,000 | 1 wei |
| T2 | 累积 10 次交易费用 | 10 ETH | 0 | ~1,000,000,000 | 10 ETH |
| T3 | 购买 Punk #7890 | 1.49 ETH | 8.5 ETH | ~1,000,000,000 | 1.49 ETH |
| T4 | Punk #7890 被售出 | 1.49 ETH | 8.5 ETH | ~1,000,000,000 | 18.49 ETH |
| T5 | 处理销售并销毁 | 1.48 ETH | 8.5 ETH | 999,000,000 | 1.48 ETH |

### 8.3 资金流向图

```mermaid
sankey-beta

%% 定义资金流向
Traders,Uniswap V4,100
Uniswap V4,Hook Contract,100
Hook Contract,Team,20
Hook Contract,PunkStrategy,80
PunkStrategy,Buy Punk,70
PunkStrategy,Bot Reward 1,1
Buy Punk,CryptoPunks Market,70
CryptoPunks Market,PunkStrategy,140
PunkStrategy,Burn Tokens,139
PunkStrategy,Bot Reward 2,1
Burn Tokens,Dead Address,139
```

**说明**：
- 假设 100 ETH 交易费用
- 80 ETH 流入协议
- 70 ETH 购买 Punk（假设价格）
- Punk 以 2 倍价格售出（140 ETH）
- 139 ETH 用于销毁代币
- 2 ETH 作为 Bot 奖励

### 8.4 关键指标监控

**协议健康度指标**：

```javascript
// 实时监控脚本
async function getProtocolMetrics() {
    const ps = await ethers.getContractAt("PunkStrategy", PS_ADDRESS);
    
    return {
        // 资金指标
        currentFees: await ps.currentFees(),
        contractBalance: await ethers.provider.getBalance(PS_ADDRESS),
        
        // 代币指标
        totalSupply: await ps.totalSupply(),
        deadBalance: await ps.balanceOf(DEAD_ADDRESS),
        burnRate: (await ps.balanceOf(DEAD_ADDRESS)) / (await ps.MAX_SUPPLY()),
        
        // 运营指标
        lastPunkSalePrice: await ps.lastPunkSalePrice(),
        reward: await ps.reward(),
        priceMultiplier: await ps.priceMultiplier(),
        
        // 派生指标
        readyToBuy: await ps.currentFees() > ethers.utils.parseEther("1"),
        canProcess: await ps.canProcessPunkSale(),
    };
}
```

**输出示例**：
```json
{
    "currentFees": "1.49 ETH",
    "contractBalance": "1.49 ETH",
    "totalSupply": "999000000000000000000000000",
    "deadBalance": "1000000000000000000000000",
    "burnRate": "0.1%",
    "lastPunkSalePrice": "8.5 ETH",
    "reward": "0.01 ETH",
    "priceMultiplier": 2000,
    "readyToBuy": true,
    "canProcess": false
}
```

### 8.5 实际案例：从费用累积到代币销毁

#### 案例背景设定

**市场环境**：
- CryptoPunk #7890 在市场上公开出售
- 当前售价：8.5 ETH
- 协议设置：
  - 奖励金额：0.01 ETH
  - 价格乘数：2.0x (2000 基点)
  - 当前累积费用：10 ETH

**初始状态**：
```javascript
{
    currentFees: 10 ETH,
    lastPunkSalePrice: 0 ETH,
    totalSupply: 1000000000 PNKSTR,
    deadBalance: 0 PNKSTR,
    contractBalance: 10 ETH,
    pnkstrPrice: 0.00000001 ETH  // 1 ETH = 100M PNKSTR
}
```

#### 第一步：费用累积

**交易活动**：
```
交易 1: Trader A 买入 1000 PNKSTR → 手续费 0.5 ETH
交易 2: Trader B 卖出 2000 PNKSTR → 手续费 1.0 ETH
交易 3: Trader C 买入 500 PNKSTR → 手续费 0.25 ETH
... (共 20 笔交易)
总手续费: 12.5 ETH
```

**费用分配**：
```
Hook 收到：12.5 ETH
→ 团队 (20%): 2.5 ETH
→ 协议 (80%): 10.0 ETH
```

**状态更新**：
```javascript
currentFees: 0 → 10 ETH
```

(继续其他步骤...)

## 12. Hook 合约详解

### 12.1 PunkStrategyHook 架构

**合约地址**：`0xfaaad5b731f52cdc9746f2414c823eca9b06e844`（主网部署地址）

**继承关系**：
```solidity
contract PunkStrategyHook is BaseHook, Ownable {
    // 实现 Uniswap V4 Hook 接口
    // 管理费用收取和分配
}
```

**核心职责**：
1. 拦截所有 PNKSTR 交易
2. 收取 1% 交易手续费
3. 分配费用（80% 协议 / 20% 团队）
4. 管理费用冷却期
5. 同步协议状态

### 12.2 Hook 权限位解析

**地址前缀分析**：
```
Hook 地址: 0xfaaad5b731f52cdc9746f2414c823eca9b06e844
前缀: 0xfaaa = 1111 1010 1010 1010 (二进制)
```

**启用的 Hook 函数**：
```solidity
function getHookPermissions() public pure override returns (Hooks.Permissions memory) {
    return Hooks.Permissions({
        beforeInitialize: true,      // ✅ 池初始化前
        afterInitialize: true,       // ✅ 池初始化后
        beforeAddLiquidity: true,    // ✅ 添加流动性前
        afterAddLiquidity: false,
        beforeRemoveLiquidity: true, // ✅ 移除流动性前
        afterRemoveLiquidity: false,
        beforeSwap: true,            // ✅ 交易前（核心功能）
        afterSwap: true,             // ✅ 交易后
        beforeDonate: false,
        afterDonate: false,
        beforeSwapReturnDelta: false,
        afterSwapReturnDelta: false,
        afterAddLiquidityReturnDelta: false,
        afterRemoveLiquidityReturnDelta: false
    });
}
```

### 12.3 费用收取机制

#### beforeSwap 函数详解

```solidity
function beforeSwap(
    address,
    PoolKey calldata,
    IPoolManager.SwapParams calldata params,
    bytes calldata
) external override returns (bytes4, BeforeSwapDelta, uint24) {
    // 步骤 1: 检查费用冷却期
    if (block.timestamp < feeCooldownEndTime) {
        // 冷却期内不收费，直接返回
        return (BaseHook.beforeSwap.selector, BeforeSwapDeltaLibrary.ZERO_DELTA, 0);
    }

    // 步骤 2: 获取交易金额
    uint256 swapAmount = params.amountSpecified < 0 
        ? uint256(-params.amountSpecified) 
        : uint256(params.amountSpecified);

    // 步骤 3: 计算手续费（默认 1%）
    uint256 totalFee = (swapAmount * swapFeePercent) / 10000;

    if (totalFee > 0) {
        // 步骤 4: 分配手续费
        uint256 protocolFee = (totalFee * protocolFeeShare) / 10000;  // 80%
        uint256 teamFee = (totalFee * teamFeeShare) / 10000;          // 20%

        // 步骤 5: 转账给 PunkStrategy
        if (protocolFee > 0) {
            IPunkStrategy(punkStrategy).addFees{value: protocolFee}();
        }

        // 步骤 6: 转账给团队
        if (teamFee > 0) {
            SafeTransferLib.forceSafeTransferETH(teamAddress, teamFee);
        }

        emit SwapFeeCollected(protocolFee, teamFee);
    }

    return (BaseHook.beforeSwap.selector, BeforeSwapDeltaLibrary.ZERO_DELTA, 0);
}
```

#### 费用计算示例

**场景 1: 买入交易**
```javascript
// 用户用 10 ETH 购买 PNKSTR
交易金额: 10 ETH
手续费 (1%): 0.1 ETH
协议收入 (80%): 0.08 ETH → PunkStrategy.currentFees
团队收入 (20%): 0.02 ETH → teamAddress
实际交换金额: 9.9 ETH → 获得 PNKSTR
```

**场景 2: 卖出交易**
```javascript
// 用户卖出 1,000,000 PNKSTR 获得 ETH
假设能换到: 10 ETH
手续费 (1%): 0.1 ETH
协议收入 (80%): 0.08 ETH
团队收入 (20%): 0.02 ETH
用户实际收到: 9.9 ETH
```

### 12.4 状态同步机制

#### punksAreAccumulating()

**调用时机**：PunkStrategy 第一次购买 Punk 时

**作用**：通知 Hook 合约协议已进入 Punk 累积阶段

```solidity
function punksAreAccumulating() external {
    if (msg.sender != punkStrategy) revert OnlyPunkStrategy();
    punksAccumulating = true;
    emit PunksAccumulatingSet(true);
}
```

**用途**：
- 标记协议状态变化
- 可用于触发不同的费用策略
- 便于链下监控和分析

#### feeCooldown()

**调用时机**：PunkStrategy 处理完 Punk 销售后

**作用**：设置 48 小时费用冷却期

```solidity
function feeCooldown() external {
    if (msg.sender != punkStrategy) revert OnlyPunkStrategy();
    feeCooldownEndTime = block.timestamp + 48 hours;
    emit FeeCooldownSet(feeCooldownEndTime);
}
```

**设计原因**：
1. **价格稳定**：Punk 销售会销毁大量代币，导致价格上涨
2. **避免抢跑**：防止 MEV 机器人在价格波动时套利
3. **公平交易**：给普通用户 48 小时无手续费交易窗口
4. **降低波动**：让市场有时间消化价格变化

**冷却期流程**：
```mermaid
sequenceDiagram
    participant PS as PunkStrategy
    participant Hook as PunkStrategyHook
    participant Traders as 交易者

    PS->>Hook: processPunkSale() 完成
    Hook->>Hook: feeCooldown()<br/>设置冷却期 48 小时
    
    rect rgb(255, 240, 240)
        Note over Traders,Hook: 冷却期内（48 小时）
        Traders->>Hook: 交易请求
        Hook->>Hook: 检查 block.timestamp < feeCooldownEndTime
        Hook-->>Traders: 不收取手续费，正常交易
    end
    
    rect rgb(240, 255, 240)
        Note over Traders,Hook: 冷却期后
        Traders->>Hook: 交易请求
        Hook->>Hook: 正常收取 1% 手续费
        Hook->>PS: addFees() 转 80%
        Hook-->>Traders: 完成交易
    end
```

### 12.5 管理功能

#### 费用参数调整

```solidity
function setFeeParameters(
    uint256 _swapFeePercent,    // 交易费率（基点）
    uint256 _protocolShare,      // 协议分成（基点）
    uint256 _teamShare           // 团队分成（基点）
) external onlyOwner {
    // 验证分成总和为 100%
    if (_protocolShare + _teamShare != 10000) revert InvalidFeeParameters();
    // 验证费率不超过 10%
    if (_swapFeePercent > 1000) revert InvalidFeeParameters();
    
    swapFeePercent = _swapFeePercent;
    protocolFeeShare = _protocolShare;
    teamFeeShare = _teamShare;
    
    emit FeeParametersUpdated(_swapFeePercent, _protocolShare, _teamShare);
}
```

**调整示例**：
```javascript
// 提高费率到 1.5%，协议分成提高到 85%
await hook.setFeeParameters(
    150,   // 1.5% 交易费
    8500,  // 85% 给协议
    1500   // 15% 给团队
);
```

#### 其他管理函数

```solidity
// 更新团队地址
function setTeamAddress(address payable _newTeamAddress) external onlyOwner;

// 更新 PunkStrategy 地址
function setPunkStrategy(address _newPunkStrategy) external onlyOwner;

// 手动重置 Punk 累积状态
function resetPunksAccumulating() external onlyOwner;

// 手动重置费用冷却
function resetFeeCooldown() external onlyOwner;

// 紧急提取 ETH
function emergencyWithdraw(address payable _to, uint256 _amount) external onlyOwner;
```

### 12.6 查询函数

```solidity
// 检查是否正在收费
function isCollectingFees() external view returns (bool) {
    return block.timestamp >= feeCooldownEndTime;
}

// 获取冷却剩余时间
function cooldownTimeRemaining() external view returns (uint256) {
    if (block.timestamp >= feeCooldownEndTime) {
        return 0;
    }
    return feeCooldownEndTime - block.timestamp;
}
```

**使用示例**：
```javascript
// 检查当前状态
const isCollecting = await hook.isCollectingFees();
console.log(`正在收费: ${isCollecting}`);

const remaining = await hook.cooldownTimeRemaining();
console.log(`冷却剩余: ${remaining / 3600} 小时`);
```

### 12.7 事件日志

```solidity
event SwapFeeCollected(uint256 protocolFee, uint256 teamFee);
event PunksAccumulatingSet(bool status);
event FeeCooldownSet(uint256 endTime);
event FeeParametersUpdated(uint256 swapFeePercent, uint256 protocolShare, uint256 teamShare);
```

**监听示例**：
```javascript
// 监听费用收取事件
hook.on("SwapFeeCollected", (protocolFee, teamFee, event) => {
    console.log(`收取手续费:`);
    console.log(`  协议: ${ethers.utils.formatEther(protocolFee)} ETH`);
    console.log(`  团队: ${ethers.utils.formatEther(teamFee)} ETH`);
});

// 监听冷却期设置
hook.on("FeeCooldownSet", (endTime, event) => {
    const date = new Date(endTime.toNumber() * 1000);
    console.log(`费用冷却期设置，结束时间: ${date}`);
});
```

### 12.8 安全机制

**1. 权限控制**
```solidity
// 只有 PunkStrategy 可以调用
modifier onlyPunkStrategy() {
    if (msg.sender != punkStrategy) revert OnlyPunkStrategy();
    _;
}

// 只有 Owner 可以调用
modifier onlyOwner() {
    _checkOwner();
    _;
}
```

**2. 参数验证**
```solidity
// 费用参数必须合法
if (_protocolShare + _teamShare != 10000) revert InvalidFeeParameters();
if (_swapFeePercent > 1000) revert InvalidFeeParameters();

// 地址不能为零
if (_newAddress == address(0)) revert ZeroAddress();
```

**3. 安全转账**
```solidity
// 使用 Solady 的安全转账库
SafeTransferLib.forceSafeTransferETH(recipient, amount);
```

### 12.9 与 PunkStrategy 的交互图

```mermaid
graph TB
    subgraph Hook["PunkStrategyHook"]
        BS[beforeSwap<br/>收取手续费]
        PC[punksAreAccumulating<br/>状态同步]
        FC[feeCooldown<br/>冷却期管理]
    end
    
    subgraph PS["PunkStrategy"]
        AF[addFees<br/>接收费用]
        BP[buyPunkAndRelist<br/>购买 Punk]
        PP[processPunkSale<br/>处理销售]
    end
    
    subgraph UV4["Uniswap V4"]
        Swap[交易执行]
    end
    
    Swap -->|触发| BS
    BS -->|80% 费用| AF
    BP -->|首次购买| PC
    PP -->|销售完成| FC
    FC -.->|48h 不收费| BS
    
    style BS fill:#ff6b6b
    style AF fill:#4ecdc4
    style FC fill:#95e1d3
```

## 8. 完整链路过程与案例分析

### 8.2 状态变化追踪

**时间线状态表**：

| 时间点 | 事件 | currentFees | lastPunkSalePrice | 总供应量 | 合约 ETH 余额 |
|--------|------|-------------|-------------------|----------|---------------|
| T0 | 部署合约 | 0 | 0 | 1,000,000,000 | 0 |
| T1 | 初始化流动性 | 0 | 0 | ~1,000,000,000 | 1 wei |
| T2 | 累积 10 次交易费用 | 10 ETH | 0 | ~1,000,000,000 | 10 ETH |
| T3 | 购买 Punk #7890 | 1.49 ETH | 8.5 ETH | ~1,000,000,000 | 1.49 ETH |
| T4 | Punk #7890 被售出 | 1.49 ETH | 8.5 ETH | ~1,000,000,000 | 18.49 ETH |
| T5 | 处理销售并销毁 | 1.48 ETH | 8.5 ETH | 999,000,000 | 1.48 ETH |

### 8.3 资金流向图

```mermaid
sankey-beta

%% 定义资金流向
Traders,Uniswap V4,100
Uniswap V4,Hook Contract,100
Hook Contract,Team,20
Hook Contract,PunkStrategy,80
PunkStrategy,Buy Punk,70
PunkStrategy,Bot Reward 1,1
Buy Punk,CryptoPunks Market,70
CryptoPunks Market,PunkStrategy,140
PunkStrategy,Burn Tokens,139
PunkStrategy,Bot Reward 2,1
Burn Tokens,Dead Address,139
```

**说明**：
- 假设 100 ETH 交易费用
- 80 ETH 流入协议
- 70 ETH 购买 Punk（假设价格）
- Punk 以 2 倍价格售出（140 ETH）
- 139 ETH 用于销毁代币
- 2 ETH 作为 Bot 奖励

### 8.4 关键指标监控

**协议健康度指标**：

```javascript
// 实时监控脚本
async function getProtocolMetrics() {
    const ps = await ethers.getContractAt("PunkStrategy", PS_ADDRESS);
    
    return {
        // 资金指标
        currentFees: await ps.currentFees(),
        contractBalance: await ethers.provider.getBalance(PS_ADDRESS),
        
        // 代币指标
        totalSupply: await ps.totalSupply(),
        deadBalance: await ps.balanceOf(DEAD_ADDRESS),
        burnRate: (await ps.balanceOf(DEAD_ADDRESS)) / (await ps.MAX_SUPPLY()),
        
        // 运营指标
        lastPunkSalePrice: await ps.lastPunkSalePrice(),
        reward: await ps.reward(),
        priceMultiplier: await ps.priceMultiplier(),
        
        // 派生指标
        readyToBuy: await ps.currentFees() > ethers.utils.parseEther("1"),
        canProcess: await ps.canProcessPunkSale(),
    };
}
```

**输出示例**：
```json
{
    "currentFees": "1.49 ETH",
    "contractBalance": "1.49 ETH",
    "totalSupply": "999000000000000000000000000",
    "deadBalance": "1000000000000000000000000",
    "burnRate": "0.1%",
    "lastPunkSalePrice": "8.5 ETH",
    "reward": "0.01 ETH",
    "priceMultiplier": 2000,
    "readyToBuy": true,
    "canProcess": false
}
```

### 8.5 实际案例：从费用累积到代币销毁

**市场环境**：
- CryptoPunk #7890 在市场上公开出售
- 当前售价：8.5 ETH
- 协议设置：
  - 奖励金额：0.01 ETH
  - 价格乘数：2.0x (2000 基点)
  - 当前累积费用：10 ETH

**初始状态**：
```javascript
{
    currentFees: 10 ETH,
    lastPunkSalePrice: 0 ETH,
    totalSupply: 1000000000 PNKSTR,
    deadBalance: 0 PNKSTR,
    contractBalance: 10 ETH,
    pnkstrPrice: 0.00000001 ETH  // 1 ETH = 100M PNKSTR
}
```

#### 案例背景设定

**交易活动**：
```
交易 1: Trader A 买入 1000 PNKSTR → 手续费 0.5 ETH
交易 2: Trader B 卖出 2000 PNKSTR → 手续费 1.0 ETH
交易 3: Trader C 买入 500 PNKSTR → 手续费 0.25 ETH
... (共 20 笔交易)
总手续费: 12.5 ETH
```

**费用分配**：
```
Hook 收到：12.5 ETH
→ 团队 (20%): 2.5 ETH
→ 协议 (80%): 10.0 ETH
```

**状态更新**：
```javascript
currentFees: 0 → 10 ETH
```

#### 第二步：Bot 触发 Punk 购买

**Bot 监控脚本检测**：
```javascript
// Bot 扫描市场
const offer = await punksContract.punksOfferedForSale(7890);
// {
//     isForSale: true,
//     punkIndex: 7890,
//     seller: 0xabc...,
//     minValue: 8.5 ETH,
//     onlySellTo: 0x0
// }

// Bot 检查协议费用
const currentFees = await punkStrategy.currentFees(); // 10 ETH
const reward = await punkStrategy.reward(); // 0.01 ETH
const totalRequired = offer.minValue + reward; // 8.51 ETH

if (currentFees >= totalRequired) {
    // 执行购买
    const tx = await punkStrategy.buyPunkAndRelist(7890);
    await tx.wait();
}
```

**交易执行**：
```
Gas Used: ~250,000
Gas Price: 30 gwei
Bot Cost: 0.0075 ETH
Bot Reward: 0.01 ETH
Bot Profit: 0.0025 ETH
```

**链上操作序列**：
1. 验证 Punk #7890 状态 ✓
2. 检查资金充足性 (10 >= 8.51) ✓
3. 调用 `buyPunk(7890)` 发送 8.5 ETH
4. 验证所有权 (owner = PunkStrategy) ✓
5. 调用 `offerPunkForSale(7890, 17 ETH)`
6. 更新 `currentFees`: 10 - 8.51 = 1.49 ETH
7. 更新 `lastPunkSalePrice`: 8.5 ETH
8. 转账 0.01 ETH 给 Bot

**状态更新**：
```javascript
{
    currentFees: 10 → 1.49 ETH,
    lastPunkSalePrice: 0 → 8.5 ETH,
    contractBalance: 10 → 1.49 ETH,
    punkOwner: PunkStrategy,
    punkListPrice: 17 ETH
}
```

#### 第三步：等待 Punk 售出

**市场活动**：
```
7 天后...
Buyer (0xdef...) 看中 Punk #7890
以 17 ETH 购买
```

**CryptoPunks 合约操作**：
```solidity
// 买家调用
punksContract.buyPunk(7890, {value: 17 ether});

// 内部操作
1. 验证 17 >= 17 ✓
2. 转移 Punk 所有权: PunkStrategy → 0xdef...
3. 转账 17 ETH: 0xdef... → PunkStrategy
4. 取消挂单
```

**状态更新**：
```javascript
{
    currentFees: 1.49 ETH (不变),
    contractBalance: 1.49 → 18.49 ETH,
    punkOwner: 0xdef...,
    punkListPrice: 0 (已售出)
}
```

#### 第四步：Bot 触发销毁处理

**Bot 监控检测**：
```javascript
// Bot 定期检查
const canProcess = await punkStrategy.canProcessPunkSale();
// true (因为 18.49 - 1.49 = 17 > 8.5)

if (canProcess) {
    const tx = await punkStrategy.processPunkSale();
    const receipt = await tx.wait();
    
    // 解析事件
    const event = receipt.events.find(e => e.event === "ProtocolFeesFromSales");
    console.log(`处理了 ${ethers.utils.formatEther(event.args[0])} ETH 的销售`);
}
```

**交易执行细节**：

1. **计算销售收益**：
```javascript
excessEth = balance - currentFees
         = 18.49 - 1.49
         = 17 ETH
```

2. **验证销售真实性**：
```javascript
excessEth > lastPunkSalePrice
17 > 8.5 ✓
```

3. **计算销毁金额**：
```javascript
burnAmount = excessEth - reward
          = 17 - 0.01
          = 16.99 ETH
```

4. **执行 Uniswap V4 交易**：
```javascript
// 路由器调用
router.swapExactTokensForTokens{value: 16.99 ether}(
    16.99 ether,              // ETH 输入
    0,                        // 最小输出 (无限制)
    true,                     // exactIn 模式
    poolKey,                  // ETH/PNKSTR 池
    "",                       // 无额外数据
    DEADADDRESS,              // 接收地址
    block.timestamp           // 截止时间
);
```

5. **Uniswap V4 计算**：
```
池子状态（交易前）:
- ETH Reserve: 1 wei
- PNKSTR Reserve: ~999,999,000 PNKSTR
- Price: 1 ETH = 100,000,000 PNKSTR

输入: 16.99 ETH
输出: ~1,699,000,000 PNKSTR (简化计算，实际会考虑滑点)

池子状态（交易后）:
- ETH Reserve: 16.99 ETH
- PNKSTR Reserve: ~998,300,000 PNKSTR
- Price: 1 ETH ≈ 58,769,858 PNKSTR (价格上涨 70%)
```

6. **代币销毁**：
```javascript
// PNKSTR 直接转入死亡地址
transfer(DEADADDRESS, 1,699,000,000);
// 这些代币永久锁定，无法再流通
```

7. **奖励发放**：
```javascript
SafeTransferLib.forceSafeTransferETH(botAddress, 0.01 ether);
```

**状态更新**：
```javascript
{
    currentFees: 1.49 - 0.01 = 1.48 ETH,
    contractBalance: 18.49 - 16.99 - 0.01 = 1.48 ETH,
    totalSupply: 1000000000 → 998301000 PNKSTR,
    deadBalance: 0 → 1699000 PNKSTR,
    burnRate: 0% → 0.17%,
    pnkstrPrice: 0.00000001 → 0.000000017 ETH (↑70%)
}
```

### 8.6 经济效益分析

#### 协议层面

**收入**：
```
Punk 购买价格: 8.5 ETH
Punk 出售价格: 17 ETH
销售利润: 17 - 8.5 = 8.5 ETH
减去奖励: 8.5 - 0.02 = 8.48 ETH
实际销毁: 16.99 ETH
```

**ROI 分析**：
```
投入资本: 8.5 ETH
销毁价值: 16.99 ETH
回报率: (16.99 - 8.5) / 8.5 = 99.88%
```

#### Bot 运营者

**单次 Punk 循环收益**：
```
购买触发奖励: 0.01 ETH
销售处理奖励: 0.01 ETH
总收入: 0.02 ETH

Gas 成本估算:
- buyPunkAndRelist: 0.0075 ETH
- processPunkSale: 0.006 ETH
总成本: 0.0135 ETH

净利润: 0.02 - 0.0135 = 0.0065 ETH
```

**月度收益预估**（假设每周完成 1 个 Punk 循环）：
```
每周: 0.0065 ETH × 1 = 0.0065 ETH
每月: 0.0065 ETH × 4 = 0.026 ETH
每年: 0.026 ETH × 12 = 0.312 ETH
```

#### 代币持有者

**价格影响**：
```
初始价格: 1 ETH = 100,000,000 PNKSTR
交易后价格: 1 ETH = 58,769,858 PNKSTR
价格涨幅: 70.18%

持有 10,000 PNKSTR 的价值变化:
初始: 10,000 × 0.00000001 = 0.0001 ETH
交易后: 10,000 × 0.000000017 = 0.00017 ETH
增值: 70%
```

**长期效应预测**（假设每月完成 4 次 Punk 循环）：

| 月份 | 累计销毁 PNKSTR | 剩余供应量 | 价格 (ETH/PNKSTR) | 涨幅 |
|------|-----------------|-----------|-------------------|------|
| 0 | 0 | 1,000,000,000 | 0.00000001 | 0% |
| 1 | 6,796,000 | 993,204,000 | 0.0000000101 | 1% |
| 3 | 20,388,000 | 979,612,000 | 0.0000000102 | 2% |
| 6 | 40,776,000 | 959,224,000 | 0.0000000104 | 4.2% |
| 12 | 81,552,000 | 918,448,000 | 0.0000000109 | 9% |

### 8.7 风险情景分析

#### 情景 A：Punk 价格暴涨

**假设**：购买后，Punk 地板价从 8.5 ETH 涨到 20 ETH

**影响**：
- 协议以 17 ETH 挂单（低于市场价）
- Punk 快速售出（好事）
- 但利润被市场吃掉部分

**建议**：动态调整价格乘数，跟踪地板价

#### 情景 B：Punk 价格暴跌

**假设**：购买后，Punk 地板价从 8.5 ETH 跌到 5 ETH

**影响**：
- 协议以 17 ETH 挂单（高于市场价）
- Punk 长期无人购买
- 资金被锁定在 NFT 中

**建议**：
1. 只购买流动性好的 Punk
2. 设置价格乘数上限
3. Owner 可以降价重新挂单（需要添加此功能）

#### 情景 C：费用不足

**假设**：交易量低迷，`currentFees` 不足以购买任何 Punk

**影响**：
- 协议无法运行
- 代币无法销毁
- 价格停滞

**建议**：
1. Owner 可以手动注入 ETH
2. 调整购买策略，购买更便宜的 Punk
3. 提高交易手续费率（Hook 层面）
