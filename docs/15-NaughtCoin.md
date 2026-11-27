# 15 - Naught Coin

## 1. Challenge Overview

- **Objective**: Reduce `balanceOf(player)` from `1,000,000 * 10**18` to `0` before the 10-year `timeLock` expires.
- **Vulnerability Category**: Incomplete Inheritance Override / Missing Authorization on Alternate ERC-20 Transfer Path.

---

## 2. Contract Source Code

```solidity
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";

contract NaughtCoin is ERC20 {
    uint256 public timeLock = block.timestamp + 10 * 365 days;
    uint256 public INITIAL_SUPPLY;
    address public player;

    constructor(address _player) ERC20("NaughtCoin", "0x0") {
        player = _player;
        INITIAL_SUPPLY = 1000000 * (10 ** uint256(decimals()));
        _mint(player, INITIAL_SUPPLY);
        emit Transfer(address(0), player, INITIAL_SUPPLY);
    }

    function transfer(address _to, uint256 _value) public override lockTokens returns (bool) {
        super.transfer(_to, _value);
    }

    modifier lockTokens() {
        if (msg.sender == player) {
            require(block.timestamp > timeLock);
            _;
        } else {
            _;
        }
    }
}
```

---

## 3. Study Notes & Observations

### A. Incomplete Inheritance Override (`transfer` vs. `transferFrom`)

- `NaughtCoin` inherits from OpenZeppelin's `ERC20`, which exposes **two** external paths to move tokens out of an address:
  1. `transfer(address to, uint256 value)` — moves tokens from `_msgSender()`.
  2. `approve(address spender, uint256 value)` + `transferFrom(address from, address to, uint256 value)` — lets an approved `spender` pull tokens from `from`.
- `NaughtCoin` only overrides `transfer()` with `lockTokens`. `approve()` and `transferFrom()` are inherited completely untouched from `ERC20`.
- Calling `approve(player, balance)` followed by `transferFrom(player, recipient, balance)` directly from `player` bypasses `lockTokens` without even needing a helper contract.

### B. Why Calling `transfer()` Through a Helper Contract Fails (`_msgSender()` != `tx.origin`)

Before using `transferFrom`, I wondered if routing `transfer()` through a separate helper contract would bypass `if (msg.sender == player)` while still moving `player`'s tokens via `_msgSender()`.

Testing this in `test_HelperContractTransferRevertsWithInsufficientBalance()` confirmed why it fails:

- OpenZeppelin's `Context._msgSender()` returns **`msg.sender`** (the immediate caller), **not** `tx.origin`.
- When `HelperCaller` calls `naughtCoin.transfer(recipient, balance)`:
  1. `lockTokens` sees `msg.sender == address(HelperCaller) != player` and lets the call through.
  2. `super.transfer()` then runs `_transfer(_msgSender(), recipient, balance)`, which attempts to debit `address(HelperCaller)` (balance `0`), reverting immediately:

     ```text
     ERC20InsufficientBalance(0x2e234DAe75C793f67A35089C9d99245E1C58470b, 0, 1000000000000000000000000)
     ```

- `transferFrom(player, recipient, balance)` is required because it explicitly sets `from = player` rather than debiting `_msgSender()`.

---

## 4. Exploit Execution & Verification

### Local Foundry Test (`test/15-NaughtCoin.t.sol`)

```bash
forge test --match-contract NaughtCoinTest -vvvv
```

```text
Ran 3 tests for test/15-NaughtCoin.t.sol:NaughtCoinTest
[PASS] test_ApproveAndTransferFromBypassesTimelock() (gas: 58859)
Logs:
  Local PoC Success: Player balance is now: 0
  Recipient balance is now: 1000000000000000000000000
[PASS] test_DirectTransferRevertsDueToTimelock() (gas: 23488)
[PASS] test_HelperContractTransferRevertsWithInsufficientBalance() (gas: 126134)
Suite result: ok. 3 passed; 0 failed; 0 skipped; finished in 1.70ms (688.60µs CPU time)
```

### Live Execution (`script/15-NaughtCoin.s.sol`)

1. Reads `balanceBefore = target.balanceOf(player)`.
2. Calls `target.approve(player, balanceBefore)`.
3. Calls `target.transferFrom(player, 0x000000000000000000000000000000000000dEaD, balanceBefore)`.
4. Verifies `target.balanceOf(player) == 0`.

```bash
make sim LEVEL=15
make exploit LEVEL=15
```

---

## 5. Key Security Takeaways

1. **Enforce transfer restrictions at the internal choke point**: Never guard only `transfer()` in an ERC-20 token. Override `_update(address from, address to, uint256 value)` (OpenZeppelin v5) or `_beforeTokenTransfer` / `_transfer` (OpenZeppelin v4) so every movement path (`transfer`, `transferFrom`, `_burn`, etc.) passes through the same check.
2. **Audit the full inherited ABI**: Inheriting a standard like `ERC20` exposes every public/external function in the parent contract. Any restriction applied only to one child override leaves the rest of the inherited surface open.
3. **Note on `super.transfer(_to, _value)`**: In the challenge contract, `transfer()` omits the `return` keyword before `super.transfer(_to, _value);`, causing it to silently return `false` even when unlocked (compiler warning `6321`).
