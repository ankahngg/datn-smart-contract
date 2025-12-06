import { parseUnits } from "viem";
import { Loan } from "./models.js";

export async function mintMockUSDC(usdc: any, to: `0x${string}`, amount: bigint, publicClient: any) {
    console.log(`Minting ${amount} USDC to ${to}...`);
    const mintTx = await usdc.write.mint([to, amount]);
    await publicClient.waitForTransactionReceipt({ hash: mintTx });
    return mintTx;
}

export function parseUSDC(amount: string):bigint {
    return parseUnits(amount, 6);
}

export async function depositEther(bank: any, from: any, amount: bigint, publicClient: any) {
    const depositTx = await bank.write.depositEther({
        account: from,
        value: amount,
    });
    await publicClient.waitForTransactionReceipt({ hash: depositTx });
}

export async function depositUSDC(bank: any, usdc: any, from: any, amount: bigint, publicClient: any) {
    // Approve USDC transfer
    const approveTx = await usdc.write.approve([bank.address, amount], { account: from });
    await publicClient.waitForTransactionReceipt({ hash: approveTx });
    // Deposit USDC to Bank
    const depositTx = await bank.write.depositUSDC({ account: from, args: [amount] });
    await publicClient.waitForTransactionReceipt({ hash: depositTx });
}

export function parseLoan(t: readonly any[]): Loan {
  return {
    id: t[0],
    borrower_public_key: t[1],
    lender_public_key: t[2],
    duration_in_months: t[3],
    interest_rate_per_month: t[4],
    credit_amount: t[5],
    eth_collateral_amount: t[6],
    start_timestamp: t[7],
    other_data: t[8],
    last_payment_timestamp: t[9],
    credit_left: t[10],
    is_liquidated: t[11],
    total_debt_left: t[12],
  };
}


