// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "./LPToken.sol";

interface IERC20 {
    function transfer(address to, uint256 amount) external returns (bool);
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
    function balanceOf(address account) external view returns (uint256);
}

contract AMM {
    IERC20  public immutable tokenA;
    IERC20  public immutable tokenB;
    LPToken public immutable lpToken;

    uint256 public reserveA;
    uint256 public reserveB;

    uint256 public constant FEE_NUM = 997;
    uint256 public constant FEE_DEN = 1000;

    event LiquidityAdded(address indexed provider, uint256 amountA, uint256 amountB, uint256 lpMinted);
    event LiquidityRemoved(address indexed provider, uint256 amountA, uint256 amountB, uint256 lpBurned);
    event Swap(address indexed user, address indexed tokenIn, uint256 amountIn, uint256 amountOut);

    constructor(address _tokenA, address _tokenB) {
        tokenA  = IERC20(_tokenA);
        tokenB  = IERC20(_tokenB);
        lpToken = new LPToken();
    }

    function addLiquidity(uint256 amountA, uint256 amountB)
        external
        returns (uint256 lpMinted)
    {
        require(amountA > 0 && amountB > 0, "Zero amounts");

        uint256 totalLP = lpToken.totalSupply();

        if (totalLP == 0) {
            lpMinted = _sqrt(amountA * amountB);
        } else {
            uint256 amountBOptimal = (amountA * reserveB) / reserveA;
            require(amountB >= amountBOptimal, "Insufficient tokenB");
            amountB  = amountBOptimal;
            lpMinted = (amountA * totalLP) / reserveA;
        }

        require(lpMinted > 0, "Zero LP minted");

        tokenA.transferFrom(msg.sender, address(this), amountA);
        tokenB.transferFrom(msg.sender, address(this), amountB);

        reserveA += amountA;
        reserveB += amountB;

        lpToken.mint(msg.sender, lpMinted);
        emit LiquidityAdded(msg.sender, amountA, amountB, lpMinted);
    }

    function removeLiquidity(uint256 lpAmount)
        external
        returns (uint256 amountA, uint256 amountB)
    {
        require(lpAmount > 0, "Zero LP amount");
        uint256 totalLP = lpToken.totalSupply();
        require(totalLP > 0, "No liquidity");

        amountA = (lpAmount * reserveA) / totalLP;
        amountB = (lpAmount * reserveB) / totalLP;
        require(amountA > 0 && amountB > 0, "Zero output");

        lpToken.burn(msg.sender, lpAmount);

        reserveA -= amountA;
        reserveB -= amountB;

        tokenA.transfer(msg.sender, amountA);
        tokenB.transfer(msg.sender, amountB);

        emit LiquidityRemoved(msg.sender, amountA, amountB, lpAmount);
    }

    function swap(address tokenIn, uint256 amountIn, uint256 minAmountOut)
        external
        returns (uint256 amountOut)
    {
        require(tokenIn == address(tokenA) || tokenIn == address(tokenB), "Invalid token");
        require(amountIn > 0, "Zero amount");

        bool swapAtoB = (tokenIn == address(tokenA));
        (uint256 rIn, uint256 rOut) = swapAtoB
            ? (reserveA, reserveB)
            : (reserveB, reserveA);

        amountOut = getAmountOut(amountIn, rIn, rOut);
        require(amountOut >= minAmountOut, "Slippage: insufficient output");

        IERC20(tokenIn).transferFrom(msg.sender, address(this), amountIn);

        if (swapAtoB) {
            reserveA += amountIn;
            reserveB -= amountOut;
            tokenB.transfer(msg.sender, amountOut);
        } else {
            reserveB += amountIn;
            reserveA -= amountOut;
            tokenA.transfer(msg.sender, amountOut);
        }

        emit Swap(msg.sender, tokenIn, amountIn, amountOut);
    }

    function getAmountOut(uint256 amountIn, uint256 rIn, uint256 rOut)
        public
        pure
        returns (uint256)
    {
        require(amountIn > 0, "Zero input");
        require(rIn > 0 && rOut > 0, "Empty reserves");
        uint256 inWithFee = amountIn * FEE_NUM;
        return (inWithFee * rOut) / (rIn * FEE_DEN + inWithFee);
    }

    function _sqrt(uint256 y) internal pure returns (uint256 z) {
        if (y > 3) {
            z = y;
            uint256 x = y / 2 + 1;
            while (x < z) { z = x; x = (y / x + x) / 2; }
        } else if (y != 0) {
            z = 1;
        }
    }
}
