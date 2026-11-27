// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

interface INaughtCoin {
    function player() external view returns (address);
    function timeLock() external view returns (uint256);
    function INITIAL_SUPPLY() external view returns (uint256);
    function balanceOf(address account) external view returns (uint256);
    function allowance(address owner, address spender) external view returns (uint256);
    function approve(address spender, uint256 value) external returns (bool);
    function transfer(address to, uint256 value) external returns (bool);
    function transferFrom(address from, address to, uint256 value) external returns (bool);
}
