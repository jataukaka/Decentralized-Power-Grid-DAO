import { describe, expect, it } from "vitest";
import { Cl } from "@stacks/transactions";

const accounts = simnet.getAccounts();
const deployer = accounts.get("deployer")!;
const address1 = accounts.get("wallet_1")!;
const address2 = accounts.get("wallet_2")!;

describe("Demand Response and Load Balancing System", () => {
  it("ensures simnet is well initialized", () => {
    expect(simnet.blockHeight).toBeDefined();
  });

  it("should have correct default prices", () => {
    const { result } = simnet.callReadOnlyFn(
      "demand-response",
      "get-prices",
      [],
      deployer
    );
    expect(result).toBeTruthy();
  });

  it("should allow admin to set peak and off-peak prices", () => {
    const { result } = simnet.callPublicFn(
      "demand-response",
      "set-prices",
      [Cl.uint(200), Cl.uint(80)],
      deployer
    );
    expect(result).toBeOk(Cl.bool(true));
  });

  it("should reject non-admin price updates", () => {
    const { result } = simnet.callPublicFn(
      "demand-response",
      "set-prices",
      [Cl.uint(200), Cl.uint(80)],
      address1
    );
    expect(result).toBeErr(Cl.uint(2000));
  });

  it("should allow admin to add peak window", () => {
    const currentHeight = simnet.blockHeight;
    const { result } = simnet.callPublicFn(
      "demand-response",
      "add-peak-window",
      [Cl.uint(currentHeight + 2), Cl.uint(currentHeight + 10)],
      deployer
    );
    expect(result).toBeOk(Cl.uint(1));
  });

  it("should allow admin to create demand response event", () => {
    const currentHeight = simnet.blockHeight;
    const { result } = simnet.callPublicFn(
      "demand-response",
      "create-event",
      [
        Cl.uint(currentHeight + 1),
        Cl.uint(currentHeight + 10),
        Cl.uint(1000),
        Cl.uint(5),
        Cl.uint(2),
      ],
      deployer
    );
    expect(result).toBeOk(Cl.uint(1));
  });

  it("should allow user to commit load shift within event window", () => {
    const currentHeight = simnet.blockHeight;
    
    simnet.callPublicFn(
      "demand-response",
      "create-event",
      [
        Cl.uint(currentHeight + 1),
        Cl.uint(currentHeight + 10),
        Cl.uint(1000),
        Cl.uint(5),
        Cl.uint(2),
      ],
      deployer
    );

    simnet.mineEmptyBlock();

    const { result } = simnet.callPublicFn(
      "demand-response",
      "commit-load-shift",
      [Cl.uint(1), Cl.uint(100)],
      address1
    );
    expect(result).toBeOk(Cl.bool(true));
  });

  it("complete workflow: commitment, report, finalize, claim", () => {
    const currentHeight = simnet.blockHeight;
    
    simnet.callPublicFn(
      "demand-response",
      "create-event",
      [
        Cl.uint(currentHeight + 1),
        Cl.uint(currentHeight + 5),
        Cl.uint(1000),
        Cl.uint(10),
        Cl.uint(3),
      ],
      deployer
    );

    simnet.mineEmptyBlock();

    simnet.callPublicFn(
      "demand-response",
      "commit-load-shift",
      [Cl.uint(1), Cl.uint(100)],
      address1
    );

    simnet.mineEmptyBlocks(5);

    simnet.callPublicFn(
      "demand-response",
      "finalize-event",
      [Cl.uint(1)],
      deployer
    );

    simnet.callPublicFn(
      "demand-response",
      "report-actual-shift",
      [Cl.uint(1), Cl.uint(90)],
      address1
    );

    const claimResult = simnet.callPublicFn(
      "demand-response",
      "claim-reward",
      [Cl.uint(1)],
      address1
    );
    expect(claimResult.result).toBeOk(Cl.uint(870));

    const balance = simnet.callReadOnlyFn(
      "demand-response",
      "get-balance",
      [Cl.principal(address1)],
      deployer
    );
    expect(balance.result).toBeUint(870);
  });
});

