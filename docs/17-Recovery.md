# 17 - Recovery

## 1. Challenge Overview

- **Objective**: Locate the lost `SimpleToken` contract deployed by `Recovery` and recover/remove its `0.001 ETH` (`lostToken.balance == 0`).
- **Vulnerability Category**: Deterministic `CREATE` Address Computation (RLP Encoding) & Unprotected `selfdestruct` (SWC-106).

---

## 2. Contract Source Code

```solidity
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

contract Recovery {
    function generateToken(string memory _name, uint256 _initialSupply) public {
        new SimpleToken(_name, msg.sender, _initialSupply);
    }
}

contract SimpleToken {
    string public name;
    mapping(address => uint256) public balances;

    constructor(string memory _name, address _creator, uint256 _initialSupply) {
        name = _name;
        balances[_creator] = _initialSupply;
    }

    receive() external payable {
        balances[msg.sender] = msg.value * 10;
    }

    function transfer(address _to, uint256 _amount) public {
        require(balances[msg.sender] >= _amount);
        balances[msg.sender] = balances[msg.sender] - _amount;
        balances[_to] = _amount;
    }

    function destroy(address payable _to) public {
        selfdestruct(_to);
    }
}
```

---

## 3. Study Notes & Observations

### A. Deterministic `CREATE` Addresses & RLP Breakdown

Even though `Recovery.generateToken()` does not return the newly created `SimpleToken` address or emit an event, every contract created with `new` (`CREATE` opcode) has a deterministic address:

$$\text{address} = \text{rightmost 20 bytes of } \text{keccak256}(\text{RLP}([\text{creator}, \text{nonce}]))$$

- **Contract Nonce Rule (EIP-161)**: Unlike EOAs (whose nonce starts at `0`), a **smart contract's nonce starts at `1`**. Because `SimpleToken` is the first contract created by `Recovery`, `nonce = 1`.
- **RLP Byte Breakdown for `[creator, 1]`**:
  - `0xd6`: RLP list prefix (`0xc0 + 22` bytes total payload length: `1 + 20 + 1 = 22`).
  - `0x94`: RLP string prefix for a 20-byte address (`0x80 + 20`).
  - `creator`: 20-byte `Recovery` instance address.
  - `0x01`: RLP encoding of `nonce = 1`.

```solidity
address lostToken = address(
    uint160(
        uint256(
            keccak256(
                abi.encodePacked(bytes1(0xd6), bytes1(0x94), recoveryAddress, bytes1(0x01))
            )
        )
    )
);
```

**Alternative ways to locate the address**:

- **Foundry helper**: `vm.computeCreateAddress(recoveryAddress, 1)` (or CLI `cast compute-address --nonce 1 <RECOVERY_ADDRESS>`).
- **Block Explorer (Mainnet / Testnets)**: Open `Recovery` on Etherscan and inspect the **Internal Transactions** tab to see the `CREATE` contract creation address directly.

### B. Unprotected `destroy()` & Post-Cancun `SELFDESTRUCT` (EIP-6780)

- `SimpleToken.destroy(address payable _to)` has **no access control**, so anyone who knows `lostToken` can call `destroy(payable(player))`.
- **EIP-6780 (Cancun upgrade) behavior** (confirmed by Solc `Warning (5159)` during compilation):
  - When `SELFDESTRUCT` is called in a **subsequent transaction** (not the same transaction in which the contract was created), the EVM **no longer deletes the contract's bytecode or storage**.
  - However, `SELFDESTRUCT` **still transfers the contract's entire ETH balance** to `_to`.
  - Because Ethernaut only checks `lostToken.balance == 0`, calling `destroy(payable(player))` still drains the `0.001 ETH` and completes the level.

---

## 4. Exploit Execution & Verification

### Local Foundry Test (`test/17-Recovery.t.sol`)

```bash
forge test --match-contract RecoveryTest -vvvv
```

```text
Ran 2 tests for test/17-Recovery.t.sol:RecoveryTest
[PASS] test_ManualRlpCreateAddressMatchesFoundryHelper() (gas: 15556)
[PASS] test_RecoverAndDrainLostTokenBalance() (gas: 50551)
Logs:
  Local PoC Success: Recovered SimpleToken at: 0x7060e9957cB51E48E906fdEcD7ffCDe82CF70291
  Lost token balance after destroy(): 0
Suite result: ok. 2 passed; 0 failed; 0 skipped; finished in 1.90ms (420.50µs CPU time)
```

### Live Execution (`script/17-Recovery.s.sol`)

```bash
make sim LEVEL=17
make exploit LEVEL=17
```

---

## 5. Key Security Takeaways

1. **Never treat an unpublished contract address as a secret**: Contract addresses from `CREATE` and `CREATE2` are deterministic, and all contract creations are publicly visible in block traces / internal transactions.
2. **Always protect destructive or fund-sweeping functions**: `destroy()` lacked `onlyOwner`, allowing any caller to sweep funds.
3. **Avoid `selfdestruct` in modern Solidity**: Deprecated under EIP-6780 (Cancun); use explicit access-controlled withdrawal functions instead.
4. _(Bonus bug in `SimpleToken.transfer`)_: Notice line 29 writes `balances[_to] = _amount;` instead of `+= _amount`, silently overwriting the recipient's existing balance!
