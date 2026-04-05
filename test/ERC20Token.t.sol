// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/ERC20Token.sol";


contract ERC20TokenTest is Test {
    ERC20Token token;
    address alice = makeAddr("alice");
    address bob   = makeAddr("bob");

    function setUp() public {
        token = new ERC20Token("Test Token", "TEST");
    }

    function test_Mint() public {
        token.mint(alice, 1000 ether);
        assertEq(token.balanceOf(alice), 1000 ether);
        assertEq(token.totalSupply(),    1000 ether);
    }

    function test_MintMultiple() public {
        token.mint(alice, 500 ether);
        token.mint(bob,   500 ether);
        assertEq(token.totalSupply(), 1000 ether);
    }

    function test_MintToZero_Reverts() public {
        vm.expectRevert("Zero address");
        token.mint(address(0), 1 ether);
    }

    function test_Mint_NonOwner_Reverts() public {
        vm.prank(alice);
        vm.expectRevert("Not owner");
        token.mint(alice, 1 ether);
    }

    function test_Transfer() public {
        token.mint(alice, 1000 ether);
        vm.prank(alice);
        token.transfer(bob, 300 ether);
        assertEq(token.balanceOf(alice), 700 ether);
        assertEq(token.balanceOf(bob),   300 ether);
    }

    function test_Transfer_InsufficientBalance_Reverts() public {
        token.mint(alice, 100 ether);
        vm.prank(alice);
        vm.expectRevert("Insufficient balance");
        token.transfer(bob, 200 ether);
    }

    function test_Transfer_ToZero_Reverts() public {
        token.mint(alice, 100 ether);
        vm.prank(alice);
        vm.expectRevert("Zero address");
        token.transfer(address(0), 100 ether);
    }

    function test_Approve() public {
        vm.prank(alice);
        token.approve(bob, 500 ether);
        assertEq(token.allowance(alice, bob), 500 ether);
    }

    function test_TransferFrom() public {
        token.mint(alice, 1000 ether);
        vm.prank(alice);
        token.approve(bob, 500 ether);

        vm.prank(bob);
        token.transferFrom(alice, bob, 300 ether);

        assertEq(token.balanceOf(alice),      700 ether);
        assertEq(token.balanceOf(bob),        300 ether);
        assertEq(token.allowance(alice, bob), 200 ether);
    }

    function test_TransferFrom_NoAllowance_Reverts() public {
        token.mint(alice, 1000 ether);
        vm.prank(bob);
        vm.expectRevert("Insufficient allowance");
        token.transferFrom(alice, bob, 100 ether);
    }

    function testFuzz_Transfer_ConservesTotal(uint256 amount) public {
        uint256 initial = 1000 ether;
        token.mint(alice, initial);
        amount = bound(amount, 0, initial);
        vm.prank(alice);
        token.transfer(bob, amount);
        assertEq(token.balanceOf(alice) + token.balanceOf(bob), initial);
    }

    function testFuzz_ApproveTransferFrom(uint256 approved, uint256 sent) public {
        uint256 balance = 1000 ether;
        token.mint(alice, balance);
        approved = bound(approved, 0, balance);
        sent     = bound(sent,     0, approved);
        vm.prank(alice);
        token.approve(bob, approved);
        vm.prank(bob);
        token.transferFrom(alice, bob, sent);
        assertEq(token.balanceOf(alice),      balance  - sent);
        assertEq(token.allowance(alice, bob), approved - sent);
    }
}


contract ERC20Handler is Test {
    ERC20Token public token;
    address[]  public actors;

    constructor(ERC20Token _token, address[] memory _actors) {
        token  = _token;
        actors = _actors;
    }

    function transfer(uint256 fromSeed, uint256 toSeed, uint256 amount) external {
        address from = actors[fromSeed % actors.length];
        address to   = actors[toSeed   % actors.length];
        uint256 bal  = token.balanceOf(from);
        if (bal == 0) return;
        amount = bound(amount, 0, bal);
        vm.prank(from);
        token.transfer(to, amount);
    }
}

contract ERC20InvariantTest is Test {
    ERC20Token   token;
    ERC20Handler handler;
    uint256      INITIAL_SUPPLY;

    function setUp() public {
        token = new ERC20Token("Invariant Token", "INV");

        address[] memory actors = new address[](3);
        actors[0] = makeAddr("actor1");
        actors[1] = makeAddr("actor2");
        actors[2] = makeAddr("actor3");

        token.mint(actors[0], 10_000 ether);
        token.mint(actors[1], 10_000 ether);
        INITIAL_SUPPLY = token.totalSupply();

        handler = new ERC20Handler(token, actors);
        targetContract(address(handler));
    }

    function invariant_TotalSupplyConstant() public view {
        assertEq(token.totalSupply(), INITIAL_SUPPLY);
    }


    function invariant_BalanceNeverExceedsTotalSupply() public view {
        address[] memory actors = new address[](3);
        actors[0] = makeAddr("actor1");
        actors[1] = makeAddr("actor2");
        actors[2] = makeAddr("actor3");
        for (uint256 i; i < actors.length; i++) {
            assertLe(token.balanceOf(actors[i]), token.totalSupply());
        }
    }
}
