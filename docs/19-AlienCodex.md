# 19 - Alien Codex

## 1. Challenge Overview

- **Objective**: Claim ownership of `AlienCodex` (`owner() == player`).
- **Vulnerability Category**: Dynamic Array Length Underflow (Solidity `< 0.6.0`) / Arbitrary Storage Write via Modular 256-Bit Slot Wrap-Around (SWC-101, SWC-124).

---

## 2. Original Source Code (Solidity `0.5.0`)

```solidity
// SPDX-License-Identifier: MIT
pragma solidity ^0.5.0;

import "../helpers/Ownable-05.sol";

contract AlienCodex is Ownable {
    // Inherited from Ownable: address private _owner; // SLOT 0 (20 bytes, right-aligned)
    bool public contact;                               // SLOT 0 (1 byte, packed next to _owner)
    bytes32[] public codex;                            // SLOT 1 (holds codex.length; elements at keccak256(1))

    modifier contacted() {
        assert(contact);
        _;
    }

    function makeContact() public {
        contact = true;
    }

    function record(bytes32 _content) public contacted {
        codex.push(_content);
    }

    function retract() public contacted {
        codex.length--; // Unchecked underflow in Solidity 0.5.0!
    }

    function revise(uint256 i, bytes32 _content) public contacted {
        codex[i] = _content;
    }
}
```

---

## 3. Study Notes & Observations

### A. Storage Layout & `baseSlot` (`keccak256(abi.encode(1))`)

- **Slot 0**: `_owner` (20 bytes from `Ownable`) + `contact` (1 byte) = 21 bytes $\le$ 32 bytes, packed right-to-left:

  ```text
  Slot 0: [ 11 zero bytes | contact (1B) | _owner (20B) ]
  ```

- **Slot 1**: `bytes32[] public codex` is a **dynamic array**, so Slot 1 stores **only `codex.length`** (initially `0`).
- **Why `baseSlot = uint256(keccak256(abi.encode(uint256(1))))`**:
  - Unlike fixed-size arrays (`bytes32[3]` in Level 12 Privacy), dynamic arrays can grow indefinitely, so Solidity cannot store elements inline after Slot 1 without colliding with subsequent state variables.
  - Solidity's standard rule for any dynamic array declared at Slot `p` (`p = 1` here):
    1. `abi.encode(uint256(1))` formats the slot index `1` as a 32-byte word (`0x0000...0001`).
    2. `keccak256(...)` hashes it to a collision-free starting slot:
       `baseSlot = 0xb10e2d527612073b26eecdfd717e6a320cf44b4afac2b0732d9fcbe2b7fa0cf6`.
    3. `uint256(...)` turns that hash into an integer so we can perform slot arithmetic.
  - Element `codex[0]` lives at `baseSlot`, `codex[1]` at `baseSlot + 1`, and `codex[i]` at `ADD(baseSlot, i) mod 2^256`.

### B. Underflowing `codex.length` (`retract()`)

1. Call `makeContact()` so `contact = true` (passes the `contacted` modifier).
2. Call `retract()` while `codex.length == 0`.
   - In Solidity `0.5.0`, `codex.length--` is unchecked: `0 - 1` underflows Slot 1 to `type(uint256).max` (`0xffff...ffff`, i.e. $2^{256} - 1$).
   - Now the bounds check `i < codex.length` inside `revise(i, _content)` passes for every storage slot in the contract.

### C. Wrap-Around Math: Why `i = (MAX - baseSlot) + 1`?

#### The 1-Digit Calculator Analogy

Imagine a **1-digit calculator** that can only display digits **`0` through `9`**:

- The largest number that fits is **`MAX = 9`**.
- The number **`10` does NOT fit**—if an addition equals `10`, the leading `1` falls off the screen and the calculator shows **`0`**.
- Suppose an array starts at **`baseSlot = 7`**:
  - `codex[0]` $\rightarrow$ `7 + 0 = 7`
  - `codex[1]` $\rightarrow$ `7 + 1 = 8`
  - `codex[2]` $\rightarrow$ `7 + 2 = 9` (`MAX`)
  - `codex[3]` $\rightarrow$ `7 + 3 = 10` $\rightarrow$ leading `1` falls off $\rightarrow$ **Slot `0`**!
- Why write `(MAX - baseSlot) + 1` instead of `10 - baseSlot`?
  Because **`10` doesn't exist on a 1-digit calculator** (`9` is the max!). Breaking `10` into `9 + 1` gives:
  $$10 - 7 = (9 - 7) + 1 = 2 + 1 = 3$$

#### The Exact 256-Bit Version (`uint256`)

In Solidity `uint256`, $2^{256}$ does not fit—the largest value is `MAX = type(uint256).max` ($2^{256} - 1$). Replacing `9` with `type(uint256).max`:

```solidity
uint256 baseSlot = uint256(keccak256(abi.encode(uint256(1))));
uint256 indexForSlot0 = (type(uint256).max - baseSlot) + 1;
```

Literal 256-bit hex addition inside `revise(indexForSlot0, ...)`:

```text
  baseSlot:   0x b10e2d527612073b26eecdfd717e6a320cf44b4afac2b0732d9fcbe2b7fa0cf6
+ index i:    0x 4ef1d2ad89edf8c4d91132028e8195cdf30bb4b5053d4f8cd260341d4805f30a
----------------------------------------------------------------------------------
= raw sum:  0x 1 0000000000000000000000000000000000000000000000000000000000000000
               ^-- 257th bit dropped by 256-bit EVM ADD opcode!
= EVM slot:   0x 0000000000000000000000000000000000000000000000000000000000000000 (SLOT 0)
```

### D. Right-Aligning `player` (`bytes32(uint256(uint160(player)))`)

`_owner` occupies the **rightmost 20 bytes** of Slot 0:

1. `uint160(player)` — converts 20-byte `address` $\rightarrow$ 160-bit `uint160` (same width).
2. `uint256(...)` — widens to 32 bytes by padding **12 zero bytes on the LEFT** (`0x000000000000000000000000<player>`).
3. `bytes32(...)` — reinterprets the 32-byte `uint256` as `bytes32` for `revise(uint256, bytes32)`.

_(Converting via `bytes20 -> bytes32` would pad zeros on the right instead, writing the address into the wrong side of Slot 0.)_

---

## 4. Exploit Execution & Verification

### Local Foundry Test (`test/19-AlienCodex.t.sol`)

Because `AlienCodex` is written in Solidity `0.5.0`, `test/19-AlienCodex.t.sol` uses `AlienCodexMock` with identical Slot 0/Slot 1 packing and inline assembly reproducing Solidity `0.5.0`'s unchecked `codex.length--` and modular slot write:

```bash
forge test --match-contract AlienCodexTest -vvvv
```

```text
Ran 2 tests for test/19-AlienCodex.t.sol:AlienCodexTest
[PASS] test_InitialStateAndPackedSlot0() (gas: 14706)
[PASS] test_UnderflowArrayLengthAndOverwriteOwner() (gas: 48534)
Logs:
  Local PoC Success: baseSlot = 80084422859880547211683076133703299733277748156566366325829078699459944778998
  Local PoC Success: indexForSlot0 = 35707666377435648211887908874984608119992236509074197713628505308453184860938
  Local PoC Success: owner is now = 0x44E97aF4418b7a17AABD8090bEA0A471a366305C
Suite result: ok. 2 passed; 0 failed; 0 skipped; finished in 1.25ms (549.78µs CPU time)
```

### Live Execution (`script/19-AlienCodex.s.sol`)

```bash
make sim LEVEL=19
make exploit LEVEL=19
```

---

## 5. Key Security Takeaways

1. **Direct `.length` assignment was removed in Solidity `0.6.0`**: Dynamic arrays can now only be resized via `.push()` and `.pop()`, where `.pop()` reverts on an empty array.
2. **Checked arithmetic in Solidity `0.8.0+`**: Integer underflow/overflow reverts automatically unless explicitly placed inside an `unchecked` block.
3. **Never allow unbounded array length manipulation**: Any contract where an attacker can underflow a dynamic array's length gains arbitrary write access to every storage slot in the contract.
