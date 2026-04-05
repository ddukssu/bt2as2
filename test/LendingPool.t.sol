// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/LendingPool.sol";
import "../src/ERC20Token.sol";

contract LendingPoolTest is Test {
    LendingPool pool;
    ERC20Token  collateral;
    ERC20Token  borrow;

    address alice      = makeAddr("alice");
    address bob        = makeAddr("bob");
    address liquidator = makeAddr("liquidator");

    // 1 collateral token = 2000 borrow tokens (scaled 1e18)
    uint256 constant PRICE = 2_000e18;

    function setUp() public {
        collateral = new ERC20Token("Collateral", "COL");
        borrow     = new ERC20Token("Borrow Token", "BRW");
        pool       = new LendingPool(address(collateral), address(borrow), PRICE);

        borrow.mint(address(pool), 10_000_000 ether);

        collateral.mint(alice,      100 ether);
        collateral.mint(bob,        100 ether);
        borrow.mint(alice,          1_000_000 ether);
        borrow.mint(liquidator,     1_000_000 ether);

        // Approvals
        vm.prank(alice);
        collateral.approve(address(pool), type(uint256).max);
        vm.prank(alice);
        borrow.approve(address(pool), type(uint256).max);

        vm.prank(bob);
        collateral.approve(address(pool), type(uint256).max);

        vm.prank(liquidator);
        borrow.approve(address(pool), type(uint256).max);
    }

    function test_Deposit() public {
        vm.prank(alice);
        pool.deposit(10 ether);
        (uint256 deposited,,,) = pool.positions(alice);
        assertEq(deposited, 10 ether);
        assertEq(pool.totalDeposits(), 10 ether);
    }

    function test_Withdraw_Partial() public {
        vm.prank(alice);
        pool.deposit(10 ether);
        vm.prank(alice);
        pool.withdraw(4 ether);
        (uint256 deposited,,,) = pool.positions(alice);
        assertEq(deposited, 6 ether);
    }

    function test_Withdraw_Full_NoDebt() public {
        vm.prank(alice);
        pool.deposit(10 ether);
        vm.prank(alice);
        pool.withdraw(10 ether);
        (uint256 deposited,,,) = pool.positions(alice);
        assertEq(deposited, 0);
    }

    function test_Borrow_WithinLTV() public {
        vm.prank(alice);
        pool.deposit(10 ether);
        vm.prank(alice);
        pool.borrow(14_000 ether);
        (,uint256 borrowed,,) = pool.positions(alice);
        assertEq(borrowed, 14_000 ether);
    }

    function test_Borrow_ExceedsLTV_Reverts() public {
        vm.prank(alice);
        pool.deposit(10 ether);
        vm.prank(alice);
        vm.expectRevert("Exceeds LTV");
        pool.borrow(16_000 ether);
    }

    function test_Borrow_ZeroCollateral_Reverts() public {
        vm.prank(alice);
        vm.expectRevert("Exceeds LTV");
        pool.borrow(1 ether);
    }

    function test_Repay_Full() public {
        vm.prank(alice);
        pool.deposit(10 ether);
        vm.prank(alice);
        pool.borrow(10_000 ether);
        vm.prank(alice);
        pool.repay(10_000 ether);
        assertEq(pool.totalDebt(alice), 0);
    }

    function test_Repay_Partial() public {
        vm.prank(alice);
        pool.deposit(10 ether);
        vm.prank(alice);
        pool.borrow(10_000 ether);
        vm.prank(alice);
        pool.repay(6_000 ether);
        (,uint256 borrowed,,) = pool.positions(alice);
        assertEq(borrowed, 4_000 ether);
    }

    function test_Withdraw_WithActiveDebt_Reverts() public {
        vm.prank(alice);
        pool.deposit(10 ether);
        vm.prank(alice);
        pool.borrow(14_000 ether);
        vm.prank(alice);
        vm.expectRevert("Health factor below 1");
        pool.withdraw(9 ether);
    }

    function test_Interest_AccruedOverTime() public {
        vm.prank(alice);
        pool.deposit(10 ether);
        vm.prank(alice);
        pool.borrow(10_000 ether);

        uint256 debtNow = pool.totalDebt(alice);

        // Warp 1 year forward
        vm.warp(block.timestamp + 365 days);

        uint256 debtLater = pool.totalDebt(alice);
        assertGt(debtLater, debtNow, "Interest must accrue");

        // ~10% APR → roughly 1000 tokens more after 1 year
        uint256 interest = debtLater - debtNow;
        assertGt(interest, 900 ether);
        assertLt(interest, 1100 ether);
    }

    // 11. Liquidation works when health factor < 1
    function test_Liquidate_UnhealthyPosition() public {
        vm.prank(alice);
        pool.deposit(10 ether);
        vm.prank(alice);
        pool.borrow(14_000 ether);

        // Drop price 50%: collateral now worth 10_000, liquidation threshold 80% = 8_000 < 14_000
        pool.setPrice(1_000e18);
        assertLt(pool.healthFactor(alice), 1e18, "Should be liquidatable");

        uint256 colBefore = collateral.balanceOf(liquidator);
        vm.prank(liquidator);
        pool.liquidate(alice, 5_000 ether);

        assertGt(collateral.balanceOf(liquidator), colBefore, "Liquidator should receive collateral");

        (uint256 deposited,,,) = pool.positions(alice);
        assertLt(deposited, 10 ether, "Alice's collateral should be reduced");
    }

    // 12. Liquidation on healthy position reverts
    function test_Liquidate_HealthyPosition_Reverts() public {
        vm.prank(alice);
        pool.deposit(10 ether);
        vm.prank(alice);
        pool.borrow(5_000 ether); // well below LTV

        vm.prank(liquidator);
        vm.expectRevert("Position is healthy");
        pool.liquidate(alice, 1_000 ether);
    }
}
