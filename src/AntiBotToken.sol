// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";

/// @title AntiBotToken
/// @notice ERC20 with anti-bot launch protection: max wallet, max tx, cooldown,
///         blacklist, trading lock, and configurable buy/sell tax routing to treasury.
contract AntiBotToken is ERC20, Ownable {
    // ─── Config ────────────────────────────────────────────────────────────────

    uint256 public constant DENOMINATOR = 10_000;

    uint256 public maxWalletBps   = 200;   // 2% of supply
    uint256 public maxTxBps       = 100;   // 1% of supply
    uint256 public buyTaxBps      = 300;   // 3%
    uint256 public sellTaxBps     = 500;   // 5%
    uint256 public cooldownSeconds = 30;

    address public treasury;
    address public dexPair;

    bool public tradingOpen;
    bool public limitsActive = true;

    // ─── State ─────────────────────────────────────────────────────────────────

    mapping(address => bool)    public blacklisted;
    mapping(address => bool)    public exemptFromLimits;
    mapping(address => bool)    public exemptFromTax;
    mapping(address => uint256) public lastTradeTimestamp;

    // ─── Events ────────────────────────────────────────────────────────────────

    event TradingOpened();
    event LimitsRemoved();
    event BlacklistUpdated(address indexed account, bool status);
    event TreasuryUpdated(address indexed newTreasury);
    event DexPairUpdated(address indexed newPair);
    event TaxUpdated(uint256 buyBps, uint256 sellBps);

    // ─── Constructor ───────────────────────────────────────────────────────────

    constructor(
        string memory name_,
        string memory symbol_,
        uint256 totalSupply_,
        address treasury_
    ) ERC20(name_, symbol_) Ownable(msg.sender) {
        require(treasury_ != address(0), "zero treasury");
        treasury = treasury_;

        exemptFromLimits[msg.sender] = true;
        exemptFromLimits[treasury_]  = true;
        exemptFromTax[msg.sender]    = true;
        exemptFromTax[treasury_]     = true;

        _mint(msg.sender, totalSupply_);
    }

    // ─── Owner Controls ────────────────────────────────────────────────────────

    function openTrading(address pair_) external onlyOwner {
        require(!tradingOpen, "already open");
        require(pair_ != address(0), "zero pair");
        dexPair   = pair_;
        tradingOpen = true;
        emit TradingOpened();
        emit DexPairUpdated(pair_);
    }

    function removeLimits() external onlyOwner {
        limitsActive = false;
        emit LimitsRemoved();
    }

    function setTax(uint256 buyBps_, uint256 sellBps_) external onlyOwner {
        require(buyBps_ <= 1000 && sellBps_ <= 1000, "tax too high"); // max 10%
        buyTaxBps  = buyBps_;
        sellTaxBps = sellBps_;
        emit TaxUpdated(buyBps_, sellBps_);
    }

    function setTreasury(address treasury_) external onlyOwner {
        require(treasury_ != address(0), "zero address");
        treasury = treasury_;
        emit TreasuryUpdated(treasury_);
    }

    function setBlacklist(address account, bool status) external onlyOwner {
        require(account != address(0), "zero address");
        blacklisted[account] = status;
        emit BlacklistUpdated(account, status);
    }

    function setExemptFromLimits(address account, bool status) external onlyOwner {
        exemptFromLimits[account] = status;
    }

    function setExemptFromTax(address account, bool status) external onlyOwner {
        exemptFromTax[account] = status;
    }

    function setMaxWallet(uint256 bps) external onlyOwner {
        require(bps >= 50, "min 0.5%"); // prevent locking liquidity
        maxWalletBps = bps;
    }

    function setMaxTx(uint256 bps) external onlyOwner {
        require(bps >= 25, "min 0.25%");
        maxTxBps = bps;
    }

    function setCooldown(uint256 seconds_) external onlyOwner {
        require(seconds_ <= 60, "max 60s");
        cooldownSeconds = seconds_;
    }

    // ─── Transfer Override ─────────────────────────────────────────────────────

    function _update(
        address from,
        address to,
        uint256 amount
    ) internal override {
        // Blacklist check
        require(!blacklisted[from] && !blacklisted[to], "blacklisted");

        // Allow minting and burning without restrictions
        if (from == address(0) || to == address(0)) {
            super._update(from, to, amount);
            return;
        }

        // Require trading open for non-exempt addresses
        if (!tradingOpen) {
            require(exemptFromLimits[from] || exemptFromLimits[to], "trading not open");
        }

        bool isBuy  = (from == dexPair);
        bool isSell = (to   == dexPair);

        // ── Limits ──────────────────────────────────────────────────────────
        if (limitsActive && !exemptFromLimits[from] && !exemptFromLimits[to]) {
            uint256 supply = totalSupply();

            // Max transaction
            require(
                amount <= (supply * maxTxBps) / DENOMINATOR,
                "exceeds maxTx"
            );

            // Max wallet (not for sells — tokens leave wallet)
            if (!isSell) {
                require(
                    balanceOf(to) + amount <= (supply * maxWalletBps) / DENOMINATOR,
                    "exceeds maxWallet"
                );
            }

            // Cooldown on buys
            if (isBuy) {
                require(
                    block.timestamp >= lastTradeTimestamp[to] + cooldownSeconds,
                    "cooldown active"
                );
                lastTradeTimestamp[to] = block.timestamp;
            }
        }

        // ── Tax ─────────────────────────────────────────────────────────────
        if (!exemptFromTax[from] && !exemptFromTax[to]) {
            uint256 taxBps = isBuy ? buyTaxBps : (isSell ? sellTaxBps : 0);
            if (taxBps > 0) {
                uint256 taxAmount = (amount * taxBps) / DENOMINATOR;
                super._update(from, treasury, taxAmount);
                amount -= taxAmount;
            }
        }

        super._update(from, to, amount);
    }
}
