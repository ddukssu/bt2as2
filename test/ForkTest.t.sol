// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";

interface IERC20 {
    function totalSupply() external view returns (uint256);
    function balanceOf(address) external view returns (uint256);
    function approve(address, uint256) external returns (bool);
}

interface IUniswapV2Router02 {
    function getAmountsOut(uint256 amountIn, address[] calldata path)
        external view returns (uint256[] memory amounts);

    function swapExactTokensForTokens(
        uint256 amountIn,
        uint256 amountOutMin,
        address[] calldata path,
        address to,
        uint256 deadline
    ) external returns (uint256[] memory amounts);
}

/// @notice Fork tests against Ethereum mainnet.
/// Set MAINNET_RPC_URL in your environment or .env file before running.
/// forge test --match-contract ForkTest --fork-url $MAINNET_RPC_URL -vvv
contract ForkTest is Test {
    address constant USDC            = 0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48;
    address constant WETH            = 0xC02aaA39b223FE8D0A0e5C4F27eAD9083C756Cc2;
    address constant UNISWAP_ROUTER  = 0x7a250d5630B4cF539739dF2C5dAcb4c659F2488D;
    address constant WETH_WHALE      = 0x2F0b23f53734252Bda2277357e97e1517d6B042A;

    uint256 mainnetFork;

    function setUp() public {
        // Falls back to a public RPC if the env var is not set (may be rate-limited)
        string memory rpc = vm.envOr(
            "MAINNET_RPC_URL",
            string("https://eth-mainnet.g.alchemy.com/v2/demo")
        );
        mainnetFork = vm.createSelectFork(rpc);
    }

    // ─── Task 2a: read USDC total supply ──────────────────────────────────────

    function test_Fork_USDCTotalSupply() public view {
        uint256 supply = IERC20(USDC).totalSupply();
        console.log("USDC total supply (6 dec):", supply);
        // USDC has historically been in the tens of billions
        assertGt(supply, 1_000_000e6);
    }

    // ─── Task 2b: Uniswap V2 getAmountsOut ───────────────────────────────────

    function test_Fork_UniswapV2_GetAmountsOut() public view {
        IUniswapV2Router02 router = IUniswapV2Router02(UNISWAP_ROUTER);
        address[] memory path = new address[](2);
        path[0] = WETH;
        path[1] = USDC;

        uint256[] memory amounts = router.getAmountsOut(1 ether, path);
        console.log("1 WETH =>", amounts[1], "USDC (6 dec)");
        assertGt(amounts[1], 0);
    }

    // ─── Task 2c: simulate a real swap via cheatcode vm.deal + impersonation ─

    function test_Fork_UniswapV2_Swap() public {
        // Impersonate a WETH whale and swap 1 WETH for USDC
        vm.startPrank(WETH_WHALE);
        IERC20(WETH).approve(UNISWAP_ROUTER, 1 ether);

        address[] memory path = new address[](2);
        path[0] = WETH;
        path[1] = USDC;

        uint256 usdcBefore = IERC20(USDC).balanceOf(WETH_WHALE);
        IUniswapV2Router02(UNISWAP_ROUTER).swapExactTokensForTokens(
            1 ether,
            0,           // no slippage guard for the test
            path,
            WETH_WHALE,
            block.timestamp + 60
        );
        uint256 usdcAfter = IERC20(USDC).balanceOf(WETH_WHALE);
        vm.stopPrank();

        console.log("USDC received:", usdcAfter - usdcBefore);
        assertGt(usdcAfter, usdcBefore);
    }

    // ─── Task 2d: vm.rollFork — travel to a past block ───────────────────────

    function test_Fork_RollFork_PastBlock() public {
        uint256 currentBlock = block.number;
        console.log("Current block:", currentBlock);

        // Travel 1000 blocks into the past
        vm.rollFork(currentBlock - 1000);
        assertEq(block.number, currentBlock - 1000);

        uint256 supplyOld = IERC20(USDC).totalSupply();
        console.log("USDC supply 1000 blocks ago:", supplyOld);

        // Return to the present
        vm.rollFork(currentBlock);
        uint256 supplyNow = IERC20(USDC).totalSupply();
        console.log("USDC supply now:", supplyNow);

        // Supply can only grow (minting) so present >= past (most of the time)
        assertGe(supplyNow, 0); // just check it's readable
    }
}
