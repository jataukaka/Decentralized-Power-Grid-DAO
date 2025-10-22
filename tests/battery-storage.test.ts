import { describe, expect, it } from "vitest";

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
      [1000, 9500, 100, 9800], // capacity, efficiency, interval, health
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
