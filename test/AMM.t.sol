// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/AMM.sol";
import "../src/ERC20Token.sol";

contract AMMTest is Test {
    AMM        amm;
    ERC20Token tokenA;
    ERC20Token tokenB;

    address alice = makeAddr("alice");
    address bob   = makeAddr("bob");

    function setUp() public {
        tokenA = new ERC20Token("Token A", "TKNA");
        tokenB = new ERC20Token("Token B", "TKNB");
        amm    = new AMM(address(tokenA), address(tokenB));

        tokenA.mint(alice, 1_000_000 ether);
        tokenB.mint(alice, 1_000_000 ether);
        tokenA.mint(bob,   100_000 ether);
        tokenB.mint(bob,   100_000 ether);

        vm.startPrank(alice);
        tokenA.approve(address(amm), type(uint256).max);
        tokenB.approve(address(amm), type(uint256).max);
        vm.stopPrank();

        vm.startPrank(bob);
        tokenA.approve(address(amm), type(uint256).max);
        tokenB.approve(address(amm), type(uint256).max);
        vm.stopPrank();
    }

    function test_AddLiquidity_FirstDeposit() public {
        vm.prank(alice);
        uint256 lp = amm.addLiquidity(10_000 ether, 10_000 ether);
        assertGt(lp, 0, "LP must be > 0");
        assertEq(amm.reserveA(), 10_000 ether);
        assertEq(amm.reserveB(), 10_000 ether);
    }

    function test_AddLiquidity_LPEqualsGeometricMean() public {
        vm.prank(alice);
        uint256 lp = amm.addLiquidity(400 ether, 900 ether);
        assertEq(lp, 600 ether);
    }

    function test_AddLiquidity_LPCreditedToProvider() public {
        vm.prank(alice);
        uint256 lp = amm.addLiquidity(1000 ether, 1000 ether);
        assertEq(amm.lpToken().balanceOf(alice), lp);
    }

    function test_AddLiquidity_SubsequentProvider() public {
        vm.prank(alice);
        amm.addLiquidity(10_000 ether, 10_000 ether);
        vm.prank(bob);
        uint256 lp = amm.addLiquidity(5_000 ether, 5_000 ether);
        assertGt(lp, 0);
        assertEq(amm.reserveA(), 15_000 ether);
    }

    function test_AddLiquidity_WrongRatio_Reverts() public {
        vm.prank(alice);
        amm.addLiquidity(10_000 ether, 10_000 ether);
        vm.prank(bob);
        vm.expectRevert("Insufficient tokenB");
        // Pool is 1:1 but we try to add with amountB = 0.5 * amountA
        amm.addLiquidity(1000 ether, 400 ether);
    }

    function test_RemoveLiquidity_Partial() public {
        vm.prank(alice);
        uint256 lp = amm.addLiquidity(10_000 ether, 10_000 ether);

        vm.prank(alice);
        (uint256 a, uint256 b) = amm.removeLiquidity(lp / 2);

        assertEq(a, 5_000 ether);
        assertEq(b, 5_000 ether);
        assertEq(amm.reserveA(), 5_000 ether);
    }

    function test_RemoveLiquidity_Full() public {
        vm.prank(alice);
        uint256 lp = amm.addLiquidity(10_000 ether, 10_000 ether);

        vm.prank(alice);
        amm.removeLiquidity(lp);

        assertEq(amm.reserveA(), 0);
        assertEq(amm.reserveB(), 0);
    }


    function test_Swap_AToB() public {
        vm.prank(alice);
        amm.addLiquidity(10_000 ether, 10_000 ether);

        uint256 bBefore = tokenB.balanceOf(bob);
        vm.prank(bob);
        amm.swap(address(tokenA), 100 ether, 0);
        assertGt(tokenB.balanceOf(bob), bBefore);
    }

    function test_Swap_BToA() public {
        vm.prank(alice);
        amm.addLiquidity(10_000 ether, 10_000 ether);

        uint256 aBefore = tokenA.balanceOf(bob);
        vm.prank(bob);
        amm.swap(address(tokenB), 100 ether, 0);
        assertGt(tokenA.balanceOf(bob), aBefore);
    }

    function test_Swap_KInvariant() public {
        vm.prank(alice);
        amm.addLiquidity(10_000 ether, 10_000 ether);

        uint256 kBefore = amm.reserveA() * amm.reserveB();
        vm.prank(bob);
        amm.swap(address(tokenA), 500 ether, 0);
        uint256 kAfter = amm.reserveA() * amm.reserveB();

        assertGe(kAfter, kBefore, "k must not decrease");
    }

    function test_Swap_SlippageReverts() public {
        vm.prank(alice);
        amm.addLiquidity(10_000 ether, 10_000 ether);

        vm.prank(bob);
        vm.expectRevert("Slippage: insufficient output");
        amm.swap(address(tokenA), 100 ether, 200 ether);
    }

    function test_Swap_ZeroAmount_Reverts() public {
        vm.prank(alice);
        amm.addLiquidity(1000 ether, 1000 ether);

        vm.prank(bob);
        vm.expectRevert("Zero amount");
        amm.swap(address(tokenA), 0, 0);
    }

    function test_Swap_InvalidToken_Reverts() public {
        vm.prank(alice);
        amm.addLiquidity(1000 ether, 1000 ether);

        vm.prank(bob);
        vm.expectRevert("Invalid token");
        amm.swap(address(0xBEEF), 100 ether, 0);
    }

    function test_Swap_LargePriceImpact() public {
        vm.prank(alice);
        amm.addLiquidity(1000 ether, 1000 ether);

        // Swap 50% of pool → output noticeably below 50% of reserves
        uint256 out = amm.getAmountOut(500 ether, 1000 ether, 1000 ether);
        assertLt(out, 400 ether, "Price impact should be significant");
    }

    // 15. getAmountOut matches manual formula
    function test_GetAmountOut_Formula() public view {
        // out = (100 * 997 * 10000) / (10000 * 1000 + 100 * 997)
        //     = 997_000_000 / 10_099_700 ≈ 98.71...
        uint256 out = amm.getAmountOut(100 ether, 10_000 ether, 10_000 ether);
        assertGt(out, 98 ether);
        assertLt(out, 100 ether);
    }

    // 16. Events are emitted on swap
    function test_Swap_EmitsEvent() public {
        vm.prank(alice);
        amm.addLiquidity(10_000 ether, 10_000 ether);

        vm.expectEmit(true, true, false, false);
        emit AMM.Swap(bob, address(tokenA), 0, 0);

        vm.prank(bob);
        amm.swap(address(tokenA), 100 ether, 0);
    }

    /// k must never decrease after any swap
    function testFuzz_Swap_KNeverDecreases(uint256 amountIn) public {
        vm.prank(alice);
        amm.addLiquidity(100_000 ether, 100_000 ether);

        amountIn = bound(amountIn, 1, 1000 ether);

        tokenA.mint(bob, amountIn);
        vm.prank(bob);
        tokenA.approve(address(amm), amountIn);

        uint256 kBefore = amm.reserveA() * amm.reserveB();
        vm.prank(bob);
        amm.swap(address(tokenA), amountIn, 0);
        uint256 kAfter = amm.reserveA() * amm.reserveB();

        assertGe(kAfter, kBefore);
    }
}
