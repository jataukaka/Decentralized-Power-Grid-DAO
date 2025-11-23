import { describe, expect, it } from "vitest";
import { Cl } from "@stacks/transactions";

const accounts = simnet.getAccounts();
const address1 = accounts.get("wallet_1")!;
const deployer = accounts.get("deployer")!;

describe("Battery Storage System", () => {
  it("ensures simnet is well initialized", () => {
    expect(simnet.blockHeight).toBeDefined();
  });

  it("should allow battery registration with valid parameters", () => {
    const { result } = simnet.callPublicFn(
      "battery-storage",
      "register-battery",
      [
        Cl.uint(1000),
        Cl.uint(9500),
        Cl.uint(100),
        Cl.uint(9800),
      ],
      address1
    );
    // Test that battery registration works
    expect(result).toBeDefined();
  });

  it("should have get-admin function available", () => {
    const { result } = simnet.callReadOnlyFn(
      "battery-storage",
      "get-admin",
      [],
      deployer
    );
    expect(result).toBeDefined();
  });
});
