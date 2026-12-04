// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

interface ISimpleToken {
    function name() external view returns (string memory);
    function balances(address account) external view returns (uint256);
    function transfer(address _to, uint256 _amount) external;
    function destroy(address payable _to) external;
}
