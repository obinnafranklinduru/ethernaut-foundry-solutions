# 18 - MagicNumber

## 1. Challenge Overview

- **Objective**: Deploy a `solver` contract whose runtime bytecode is **$\le 10$ bytes** and returns `42` (`0x2a`) when `whatIsTheMeaningOfLife()` is called, then register it via `MagicNum.setSolver(solver)`.
- **Concepts Covered**: Raw EVM Opcodes, Stack Machine Execution, Creation Bytecode (Initcode) vs. Runtime Bytecode, Inline Assembly `create`.

---

## 2. Contract Source Code

```solidity
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

contract MagicNum {
    address public solver;

    constructor() {}

    function setSolver(address _solver) public {
        solver = _solver;
    }
}
```

---

## 3. Study Notes & Bytecode Breakdown

### A. Why Raw Opcodes Are Needed

Even a minimal Solidity contract compiles to 60+ bytes due to the ABI function selector dispatcher, `CALLVALUE` non-payable checks, free-memory pointer initialization (`6080604052`), and CBOR compiler metadata. To fit within **10 bytes**, we skip selector matching entirely and write raw EVM opcodes that always return `42` (`0x2a`).

### B. 10-Byte Runtime Bytecode (`0x602a60005260206000f3`)

The EVM stack is **LIFO (Last-In, First-Out)**, so arguments are pushed in reverse order (last pushed = first popped):

| Step |   Hex   | Opcode       | Stack (Top $\rightarrow$ Bottom) | Effect                                               | Size |
| :--: | :-----: | :----------- | :------------------------------- | :--------------------------------------------------- | :--: |
|  1   | `60 2a` | `PUSH1 0x2a` | `[0x2a]`                         | Push `42` (`0x2a`)                                   | 2 B  |
|  2   | `60 00` | `PUSH1 0x00` | `[0x00, 0x2a]`                   | Push memory offset `0`                               | 2 B  |
|  3   |  `52`   | `MSTORE`     | `[]`                             | Writes 32-byte `0x000...002a` to memory `0x00..0x1f` | 1 B  |
|  4   | `60 20` | `PUSH1 0x20` | `[0x20]`                         | Push return size `32` bytes (`0x20`)                 | 2 B  |
|  5   | `60 00` | `PUSH1 0x00` | `[0x00, 0x20]`                   | Push memory offset `0`                               | 2 B  |
|  6   |  `f3`   | `RETURN`     | `[]`                             | Returns 32 bytes from memory `0x00..0x1f` (`42`)     | 1 B  |

**Total runtime bytecode**: `602a60005260206000f3` (**10 bytes**).

### C. 19-Byte Creation Bytecode / Initcode (`0x69602a60005260206000f3600052600a6016f3`)

Creation bytecode runs **once** during deployment and is **not** counted in `extcodesize`. Its only job is to return the 10-byte runtime bytecode so the EVM stores it at the new address:

| Hex                       | Opcode             | Effect                                                                                                          |
| :------------------------ | :----------------- | :-------------------------------------------------------------------------------------------------------------- |
| `69 602a60005260206000f3` | `PUSH10 <runtime>` | Pushes the 10-byte runtime code (right-aligned in a 32-byte word)                                               |
| `60 00`                   | `PUSH1 0x00`       | Memory offset `0`                                                                                               |
| `52`                      | `MSTORE`           | Stores `0x0000...0000 602a60005260206000f3` at `0x00..0x1f` (runtime bytes sit at offset `32 - 10 = 22 = 0x16`) |
| `60 0a`                   | `PUSH1 0x0a`       | Return size = `10` bytes (`0x0a`)                                                                               |
| `60 16`                   | `PUSH1 0x16`       | Memory offset = `22` (`0x16`)                                                                                   |
| `f3`                      | `RETURN`           | Returns the 10-byte runtime bytecode to the EVM                                                                 |

### D. Deploying Raw Bytecode via Inline Assembly `create`

In Solidity memory, a `bytes memory initcode` variable stores its byte length in the first 32 bytes (`mload(initcode)`), followed by the actual raw bytes starting at `add(initcode, 0x20)`:

```solidity
assembly {
    solver := create(0, add(initcode, 0x20), mload(initcode))
}
```

---

## 4. Exploit Execution & Verification

### Local Foundry Test (`test/18-MagicNumber.t.sol`)

```bash
forge test --match-contract MagicNumberTest -vvvv
```

```text
Ran 1 test for test/18-MagicNumber.t.sol:MagicNumberTest
[PASS] test_DeployTenByteSolverAndReturn42() (gas: 71892)
Logs:
  Local PoC Success: Deployed 10-byte solver at: 0x2e234DAe75C793f67A35089C9d99245E1C58470b
  Runtime code length: 10
  whatIsTheMeaningOfLife() returned: 42
Suite result: ok. 1 passed; 0 failed; 0 skipped; finished in 450.02µs (158.19µs CPU time)
```

Key trace observations:

```text
    ├─ [2018] → new <unknown>@0x2e234DAe75C793f67A35089C9d99245E1C58470b
    │   └─ ← [Return] 10 bytes of code
    ├─ [18] 0x2e234DAe75C793f67A35089C9d99245E1C58470b::whatIsTheMeaningOfLife() [staticcall]
    │   └─ ← [Return] 42
```

Executing the raw 10-byte runtime contract costs only **18 gas**!

### Live Execution (`script/18-MagicNumber.s.sol`)

```bash
make sim LEVEL=18
make exploit LEVEL=18
```

---

## 5. Key Takeaways

1. **Creation bytecode vs. runtime bytecode**: Initcode executes once to construct and `RETURN` the runtime bytecode; only the returned bytes are stored on-chain and measured by `extcodesize`.
2. **ABI dispatch is a Solidity convention, not an EVM requirement**: At the EVM level, contracts simply receive raw `calldata` and return raw bytes from memory via `RETURN(offset, size)`.
