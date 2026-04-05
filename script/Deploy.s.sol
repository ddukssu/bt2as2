// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Script.sol";
import "../src/ERC20Token.sol";
import "../src/AMM.sol";
import "../src/LendingPool.sol";

contract Deploy is Script {
    function run() external {
        uint256 deployerKey = vm.envUint("PRIVATE_KEY");
        vm.startBroadcast(deployerKey);

        // Deploy two ERC-20 tokens
        ERC20Token tokenA = new ERC20Token("Token A", "TKNA");
        ERC20Token tokenB = new ERC20Token("Token B", "TKNB");
        console.log("TokenA:", address(tokenA));
        console.log("TokenB:", address(tokenB));

        // Deploy AMM
        AMM amm = new AMM(address(tokenA), address(tokenB));
        console.log("AMM:   ", address(amm));
        console.log("LP:    ", address(amm.lpToken()));

        // Deploy LendingPool (1 TKNA = 2000 TKNB, price in 1e18)
        LendingPool pool = new LendingPool(address(tokenA), address(tokenB), 2_000e18);
        console.log("Pool:  ", address(pool));

        // Seed pool with borrow tokens
        tokenB.mint(address(pool), 1_000_000 ether);

        vm.stopBroadcast();
    }
}
