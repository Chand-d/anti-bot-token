// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Test.sol";

import {AntiBotToken} from "../src/AntiBotToken.sol";

contract AntiBotTokenTest is Test {
    uint256 internal constant SUPPLY = 1_000_000 ether;

    AntiBotToken internal token;

    address internal treasury = makeAddr("treasury");
    address internal pair = makeAddr("pair");
    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");

    function setUp() public {
        token = new AntiBotToken("Pheonix", "PHX", SUPPLY, treasury);
        token.transfer(pair, 200_000 ether);
        token.openTrading(pair);
        vm.warp(31);
    }

    function test_BuyAppliesTaxAndCooldown() public {
        vm.prank(pair);
        token.transfer(alice, 10_000 ether);

        assertEq(token.balanceOf(alice), 9_700 ether);
        assertEq(token.balanceOf(treasury), 300 ether);

        vm.prank(pair);
        vm.expectRevert("cooldown active");
        token.transfer(alice, 100 ether);
    }

    function test_SellAppliesConfiguredSellTax() public {
        vm.prank(pair);
        token.transfer(alice, 10_000 ether);

        vm.warp(block.timestamp + token.cooldownSeconds());

        vm.prank(alice);
        token.transfer(pair, 1_000 ether);

        assertEq(token.balanceOf(treasury), 350 ether);
        assertEq(token.balanceOf(pair), 190_950 ether);
    }

    function test_MaxWalletLimitBlocksOversizedBuy() public {
        vm.prank(pair);
        token.transfer(alice, 10_000 ether);

        vm.warp(block.timestamp + token.cooldownSeconds());
        token.setMaxTx(200);

        vm.prank(pair);
        vm.expectRevert("exceeds maxWallet");
        token.transfer(alice, 11_000 ether);
    }

    function test_TradingLockBlocksPeerTransfersBeforeLaunch() public {
        AntiBotToken closedToken = new AntiBotToken("Closed", "CLD", SUPPLY, treasury);
        closedToken.transfer(alice, 1_000 ether);

        vm.prank(alice);
        vm.expectRevert("trading not open");
        closedToken.transfer(bob, 100 ether);
    }
}
