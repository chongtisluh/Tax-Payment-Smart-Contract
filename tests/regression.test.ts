import { describe, expect, it, beforeEach } from "vitest";
import { Cl } from "@stacks/transactions";

const accounts = simnet.getAccounts();
const address1 = accounts.get("wallet_1")!;
const address2 = accounts.get("wallet_2")!;
const deployer = accounts.get("deployer")!;

describe("Regression Tests - Existing Functionality", () => {
  beforeEach(() => {
    // Fresh state for each test
  });

  describe("Core Contract Functions", () => {
    it("should register taxpayers successfully", () => {
      const { result } = simnet.callPublicFn(
        "Tax-Payment-Smart-Contract",
        "register-taxpayer",
        [
          Cl.principal(address1),
          Cl.uint(5000),
          Cl.stringAscii("income")
        ],
        deployer
      );

      expect(result).toBeOk(Cl.bool(true));

      // Verify taxpayer was registered
      const { result: taxpayerInfo } = simnet.callReadOnlyFn(
        "Tax-Payment-Smart-Contract",
        "get-taxpayer-info",
        [Cl.principal(address1)],
        deployer
      );

      expect(taxpayerInfo).toBeSome();
    });

    it("should process tax payments correctly", () => {
      // Register taxpayer first
      simnet.callPublicFn(
        "Tax-Payment-Smart-Contract",
        "register-taxpayer",
        [
          Cl.principal(address1),
          Cl.uint(1000),
          Cl.stringAscii("income")
        ],
        deployer
      );

      // Make payment
      const { result } = simnet.callPublicFn(
        "Tax-Payment-Smart-Contract",
        "pay-tax",
        [
          Cl.uint(500),
          Cl.stringAscii("income")
        ],
        address1
      );

      expect(result).toBeOk();
      
      // Check updated taxpayer info
      const { result: taxpayerInfo } = simnet.callReadOnlyFn(
        "Tax-Payment-Smart-Contract",
        "get-taxpayer-info",
        [Cl.principal(address1)],
        deployer
      );

      expect(taxpayerInfo).toBeSome();
      if (taxpayerInfo.type === "some") {
        const info = taxpayerInfo.value as any;
        expect(info.data["amount-paid"]).toStrictEqual(Cl.uint(500));
      }
    });

    it("should calculate penalties correctly", () => {
      // Register taxpayer
      simnet.callPublicFn(
        "Tax-Payment-Smart-Contract",
        "register-taxpayer",
        [
          Cl.principal(address1),
          Cl.uint(2000),
          Cl.stringAscii("income")
        ],
        deployer
      );

      // Check penalty calculation
      const { result } = simnet.callReadOnlyFn(
        "Tax-Payment-Smart-Contract",
        "calculate-penalty",
        [Cl.principal(address1)],
        deployer
      );

      expect(result).toBeOk();
    });

    it("should handle tax rate management", () => {
      // Set a new tax rate
      const { result } = simnet.callPublicFn(
        "Tax-Payment-Smart-Contract",
        "set-tax-rate",
        [
          Cl.stringAscii("property"),
          Cl.uint(25)
        ],
        deployer
      );

      expect(result).toBeOk(Cl.bool(true));

      // Verify rate was set
      const { result: rate } = simnet.callReadOnlyFn(
        "Tax-Payment-Smart-Contract",
        "get-tax-rate-by-type",
        [Cl.stringAscii("property")],
        deployer
      );

      expect(rate).toStrictEqual(Cl.uint(25));
    });

    it("should update system parameters", () => {
      // Update default tax rate
      const { result: rateResult } = simnet.callPublicFn(
        "Tax-Payment-Smart-Contract",
        "update-default-tax-rate",
        [Cl.uint(20)],
        deployer
      );

      expect(rateResult).toBeOk(Cl.bool(true));

      // Update payment deadline
      const { result: deadlineResult } = simnet.callPublicFn(
        "Tax-Payment-Smart-Contract",
        "update-payment-deadline",
        [Cl.uint(60000)],
        deployer
      );

      expect(deadlineResult).toBeOk(Cl.bool(true));

      // Update penalty rate
      const { result: penaltyResult } = simnet.callPublicFn(
        "Tax-Payment-Smart-Contract",
        "update-penalty-rate",
        [Cl.uint(10)],
        deployer
      );

      expect(penaltyResult).toBeOk(Cl.bool(true));
    });

    it("should handle penalty applications", () => {
      // Register taxpayer
      simnet.callPublicFn(
        "Tax-Payment-Smart-Contract",
        "register-taxpayer",
        [
          Cl.principal(address1),
          Cl.uint(3000),
          Cl.stringAscii("income")
        ],
        deployer
      );

      // Apply penalty
      const { result } = simnet.callPublicFn(
        "Tax-Payment-Smart-Contract",
        "apply-penalty-to-taxpayer",
        [Cl.principal(address1)],
        deployer
      );

      expect(result).toBeOk();
    });

    it("should manage ownership transfer", () => {
      const { result } = simnet.callPublicFn(
        "Tax-Payment-Smart-Contract",
        "transfer-ownership",
        [Cl.principal(address1)],
        deployer
      );

      expect(result).toBeOk(Cl.bool(true));

      // Verify new owner
      const { result: owner } = simnet.callReadOnlyFn(
        "Tax-Payment-Smart-Contract",
        "get-contract-owner",
        [],
        deployer
      );

      expect(owner).toStrictEqual(Cl.principal(address1));

      // Transfer back for other tests
      simnet.callPublicFn(
        "Tax-Payment-Smart-Contract",
        "transfer-ownership",
        [Cl.principal(deployer)],
        address1
      );
    });
  });

  describe("Read-only Functions Integrity", () => {
    it("should provide correct contract balance", () => {
      const { result } = simnet.callReadOnlyFn(
        "Tax-Payment-Smart-Contract",
        "get-contract-balance",
        [],
        deployer
      );

      expect(result).toBeUint();
    });

    it("should calculate tax owed correctly", () => {
      const { result } = simnet.callReadOnlyFn(
        "Tax-Payment-Smart-Contract",
        "calculate-tax-owed",
        [
          Cl.principal(address1),
          Cl.uint(10000),
          Cl.stringAscii("income")
        ],
        deployer
      );

      expect(result).toBeOk();
    });

    it("should check payment overdue status", () => {
      // Register taxpayer first
      simnet.callPublicFn(
        "Tax-Payment-Smart-Contract",
        "register-taxpayer",
        [
          Cl.principal(address1),
          Cl.uint(1000),
          Cl.stringAscii("income")
        ],
        deployer
      );

      const { result } = simnet.callReadOnlyFn(
        "Tax-Payment-Smart-Contract",
        "is-payment-overdue",
        [Cl.principal(address1)],
        deployer
      );

      expect(result).toBeBool();
    });

    it("should provide payment status information", () => {
      // Register taxpayer
      simnet.callPublicFn(
        "Tax-Payment-Smart-Contract",
        "register-taxpayer",
        [
          Cl.principal(address1),
          Cl.uint(2000),
          Cl.stringAscii("income")
        ],
        deployer
      );

      const { result } = simnet.callReadOnlyFn(
        "Tax-Payment-Smart-Contract",
        "get-payment-status",
        [Cl.principal(address1)],
        deployer
      );

      expect(result).toBeTuple();
      if (result.type === "tuple") {
        expect(result.data).toHaveProperty("fully-paid");
        expect(result.data).toHaveProperty("remaining-balance");
        expect(result.data).toHaveProperty("overdue");
        expect(result.data).toHaveProperty("penalty-applied");
      }
    });

    it("should get taxpayer balance correctly", () => {
      // Register taxpayer
      simnet.callPublicFn(
        "Tax-Payment-Smart-Contract",
        "register-taxpayer",
        [
          Cl.principal(address1),
          Cl.uint(1500),
          Cl.stringAscii("income")
        ],
        deployer
      );

      const { result } = simnet.callReadOnlyFn(
        "Tax-Payment-Smart-Contract",
        "get-taxpayer-balance",
        [Cl.principal(address1)],
        deployer
      );

      expect(result).toStrictEqual(Cl.uint(1500));
    });
  });

  describe("Access Control Integrity", () => {
    it("should prevent unauthorized taxpayer registration", () => {
      const { result } = simnet.callPublicFn(
        "Tax-Payment-Smart-Contract",
        "register-taxpayer",
        [
          Cl.principal(address2),
          Cl.uint(1000),
          Cl.stringAscii("income")
        ],
        address1 // Not the owner
      );

      expect(result).toBeErr(Cl.uint(100)); // ERR_UNAUTHORIZED
    });

    it("should prevent unauthorized tax rate changes", () => {
      const { result } = simnet.callPublicFn(
        "Tax-Payment-Smart-Contract",
        "set-tax-rate",
        [
          Cl.stringAscii("sales"),
          Cl.uint(8)
        ],
        address1 // Not the owner
      );

      expect(result).toBeErr(Cl.uint(100)); // ERR_UNAUTHORIZED
    });

    it("should prevent unauthorized system parameter updates", () => {
      const { result } = simnet.callPublicFn(
        "Tax-Payment-Smart-Contract",
        "update-default-tax-rate",
        [Cl.uint(50)],
        address1 // Not the owner
      );

      expect(result).toBeErr(Cl.uint(100)); // ERR_UNAUTHORIZED
    });

    it("should prevent unauthorized ownership transfers", () => {
      const { result } = simnet.callPublicFn(
        "Tax-Payment-Smart-Contract",
        "transfer-ownership",
        [Cl.principal(address2)],
        address1 // Not the owner
      );

      expect(result).toBeErr(Cl.uint(100)); // ERR_UNAUTHORIZED
    });
  });

  describe("Error Handling Integrity", () => {
    it("should handle invalid tax payments", () => {
      // Try to pay without being registered
      const { result } = simnet.callPublicFn(
        "Tax-Payment-Smart-Contract",
        "pay-tax",
        [
          Cl.uint(500),
          Cl.stringAscii("income")
        ],
        address1
      );

      expect(result).toBeErr(Cl.uint(103)); // ERR_NOT_FOUND
    });

    it("should handle invalid amounts", () => {
      const { result } = simnet.callPublicFn(
        "Tax-Payment-Smart-Contract",
        "register-taxpayer",
        [
          Cl.principal(address1),
          Cl.uint(0), // Invalid amount
          Cl.stringAscii("income")
        ],
        deployer
      );

      expect(result).toBeErr(Cl.uint(101)); // ERR_INVALID_AMOUNT
    });

    it("should handle invalid tax rates", () => {
      const { result } = simnet.callPublicFn(
        "Tax-Payment-Smart-Contract",
        "set-tax-rate",
        [
          Cl.stringAscii("invalid"),
          Cl.uint(150) // Invalid rate > 100
        ],
        deployer
      );

      expect(result).toBeErr(Cl.uint(104)); // ERR_INVALID_TAX_RATE
    });
  });

  describe("Audit Integration Verification", () => {
    it("should create audit entries for all state changes", () => {
      const initialCounter = simnet.callReadOnlyFn(
        "Tax-Payment-Smart-Contract",
        "get-audit-counter",
        [],
        deployer
      );

      // Register taxpayer (should create audit entry)
      simnet.callPublicFn(
        "Tax-Payment-Smart-Contract",
        "register-taxpayer",
        [
          Cl.principal(address1),
          Cl.uint(1000),
          Cl.stringAscii("income")
        ],
        deployer
      );

      // Make payment (should create audit entry)
      simnet.callPublicFn(
        "Tax-Payment-Smart-Contract",
        "pay-tax",
        [
          Cl.uint(500),
          Cl.stringAscii("income")
        ],
        address1
      );

      // Set tax rate (should create audit entry)
      simnet.callPublicFn(
        "Tax-Payment-Smart-Contract",
        "set-tax-rate",
        [
          Cl.stringAscii("property"),
          Cl.uint(30)
        ],
        deployer
      );

      const finalCounter = simnet.callReadOnlyFn(
        "Tax-Payment-Smart-Contract",
        "get-audit-counter",
        [],
        deployer
      );

      // Should have created multiple audit entries
      expect(Number((finalCounter.result as any).value)).toBeGreaterThan(
        Number((initialCounter.result as any).value)
      );
    });

    it("should not affect read-only function performance", () => {
      const start = Date.now();
      
      // Call multiple read-only functions
      simnet.callReadOnlyFn("Tax-Payment-Smart-Contract", "get-contract-balance", [], deployer);
      simnet.callReadOnlyFn("Tax-Payment-Smart-Contract", "get-default-tax-rate", [], deployer);
      simnet.callReadOnlyFn("Tax-Payment-Smart-Contract", "get-payment-deadline", [], deployer);
      simnet.callReadOnlyFn("Tax-Payment-Smart-Contract", "get-total-collected", [], deployer);
      simnet.callReadOnlyFn("Tax-Payment-Smart-Contract", "get-penalty-rate", [], deployer);
      
      const end = Date.now();
      
      // Should complete reasonably quickly (within 1 second in test environment)
      expect(end - start).toBeLessThan(1000);
    });
  });
});
