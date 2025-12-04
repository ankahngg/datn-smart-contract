export type LoanApplication = {
    id : bigint;
    borrower_public_key : `0x${string}`;
    duration_in_months : bigint;
    interest_rate_per_month : bigint;
    credit_amount : bigint;
    eth_collateral_amount : bigint;
    other_data : string;
};