// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

interface IERC20 {
    function transfer(address to, uint256 amount) external returns (bool);
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
}

contract LendingPool {
    IERC20  public immutable collateralToken;
    IERC20  public immutable borrowToken;

    uint256 public collateralPrice;
    address public owner;

    uint256 public constant LTV_BPS                = 7500;
    uint256 public constant LIQ_THRESHOLD_BPS      = 8000;
    uint256 public constant LIQ_BONUS_BPS          = 500;
    uint256 public constant BPS                    = 10_000;

    uint256 public constant RATE_PER_SECOND = 3_170_979_200;

    struct Position {
        uint256 deposited;
        uint256 borrowed;
        uint256 interestAccrued;
        uint256 lastUpdate;
    }

    mapping(address => Position) public positions;
    uint256 public totalDeposits;
    uint256 public totalBorrowed;

    event Deposited(address indexed user, uint256 amount);
    event Withdrawn(address indexed user, uint256 amount);
    event Borrowed(address indexed user, uint256 amount);
    event Repaid(address indexed user, uint256 amount);
    event Liquidated(
        address indexed user,
        address indexed liquidator,
        uint256 debtRepaid,
        uint256 collateralSeized
    );

    constructor(address _collateral, address _borrow, uint256 _price) {
        collateralToken = IERC20(_collateral);
        borrowToken     = IERC20(_borrow);
        collateralPrice = _price;
        owner           = msg.sender;
    }

    function setPrice(uint256 newPrice) external {
        require(msg.sender == owner, "Not owner");
        collateralPrice = newPrice;
    }

    function totalDebt(address user) public view returns (uint256) {
        Position storage p = positions[user];
        if (p.borrowed == 0) return p.interestAccrued;
        uint256 elapsed  = block.timestamp - p.lastUpdate;
        uint256 newInt   = (p.borrowed * RATE_PER_SECOND * elapsed) / 1e18;
        return p.borrowed + p.interestAccrued + newInt;
    }

    function healthFactor(address user) public view returns (uint256) {
        uint256 debt = totalDebt(user);
        if (debt == 0) return type(uint256).max;
        Position storage p = positions[user];
        uint256 collateralValue = (p.deposited * collateralPrice) / 1e18;
        uint256 maxDebt         = (collateralValue * LIQ_THRESHOLD_BPS) / BPS;
        return (maxDebt * 1e18) / debt;
    }

    function deposit(uint256 amount) external {
        require(amount > 0, "Zero amount");
        _accrue(msg.sender);
        collateralToken.transferFrom(msg.sender, address(this), amount);
        positions[msg.sender].deposited += amount;
        totalDeposits                   += amount;
        emit Deposited(msg.sender, amount);
    }

    function withdraw(uint256 amount) external {
        require(amount > 0, "Zero amount");
        _accrue(msg.sender);
        Position storage p = positions[msg.sender];
        require(p.deposited >= amount, "Insufficient collateral");
        p.deposited -= amount;
        require(healthFactor(msg.sender) >= 1e18, "Health factor below 1");
        totalDeposits -= amount;
        collateralToken.transfer(msg.sender, amount);
        emit Withdrawn(msg.sender, amount);
    }

    function borrow(uint256 amount) external {
        require(amount > 0, "Zero amount");
        _accrue(msg.sender);
        Position storage p = positions[msg.sender];
        uint256 collateralValue = (p.deposited * collateralPrice) / 1e18;
        uint256 maxBorrow       = (collateralValue * LTV_BPS) / BPS;
        require(totalDebt(msg.sender) + amount <= maxBorrow, "Exceeds LTV");
        p.borrowed    += amount;
        totalBorrowed += amount;
        borrowToken.transfer(msg.sender, amount);
        emit Borrowed(msg.sender, amount);
    }

    function repay(uint256 amount) external {
        require(amount > 0, "Zero amount");
        _accrue(msg.sender);
        Position storage p = positions[msg.sender];
        uint256 debt = totalDebt(msg.sender);
        if (amount > debt) amount = debt;

        borrowToken.transferFrom(msg.sender, address(this), amount);
        _reduceDebt(p, amount);
        emit Repaid(msg.sender, amount);
    }

    function liquidate(address user, uint256 debtAmount) external {
        require(healthFactor(user) < 1e18, "Position is healthy");
        _accrue(user);
        Position storage p = positions[user];

        uint256 debt = totalDebt(user);
        if (debtAmount > debt) debtAmount = debt;

        uint256 collateralSeized =
            (debtAmount * 1e18 * (BPS + LIQ_BONUS_BPS)) / (collateralPrice * BPS);
        if (collateralSeized > p.deposited) collateralSeized = p.deposited;

        borrowToken.transferFrom(msg.sender, address(this), debtAmount);
        _reduceDebt(p, debtAmount);

        p.deposited   -= collateralSeized;
        totalDeposits -= collateralSeized;

        collateralToken.transfer(msg.sender, collateralSeized);
        emit Liquidated(user, msg.sender, debtAmount, collateralSeized);
    }

    function _accrue(address user) internal {
        Position storage p = positions[user];
        if (p.lastUpdate == 0) { p.lastUpdate = block.timestamp; return; }
        if (p.borrowed > 0) {
            uint256 elapsed     = block.timestamp - p.lastUpdate;
            p.interestAccrued  += (p.borrowed * RATE_PER_SECOND * elapsed) / 1e18;
        }
        p.lastUpdate = block.timestamp;
    }

    function _reduceDebt(Position storage p, uint256 amount) internal {
        if (amount <= p.interestAccrued) {
            p.interestAccrued -= amount;
        } else {
            uint256 remaining   = amount - p.interestAccrued;
            p.interestAccrued   = 0;
            if (remaining > p.borrowed) remaining = p.borrowed;
            p.borrowed         -= remaining;
            totalBorrowed      -= remaining;
        }
    }
}
