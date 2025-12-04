import { parseUnits } from "viem";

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



