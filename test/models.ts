export type LoanApplication = {
    id : bigint;
    borrower_public_key : `0x${string}`;
    duration_in_months : bigint;
    interest_rate_per_month : bigint;
    credit_amount : bigint;
    eth_collateral_amount : bigint;
    other_data : string;
};

export type Loan = {
    id : bigint;
    borrower_public_key : `0x${string}`;
    lender_public_key : `0x${string}`;
    duration_in_months : bigint;
    interest_rate_per_month : bigint;
    credit_amount : bigint;
    eth_collateral_amount : bigint;
    start_timestamp : bigint;
    other_data : string;
    last_payment_timestamp : bigint;
    credit_left : bigint;
    is_liquidated : boolean;
    total_debt_left : bigint;
};

export type PayLoanResult = {
    loan_id : bigint, 
    borrower: `0x${string}`, 
    lender: `0x${string}`,
    timestamp : bigint,
    amount : bigint,
    residual_amount: bigint,
    credit_threshold : bigint,
    credit_left: bigint,
};

export type PrePayLoanResult = {
    loan_id : bigint, 
    borrower: `0x${string}`,
    lender: `0x${string}`,
    timestamp : bigint,
    total_payment : bigint,
};

export type CheckLiquidationResult = {
    loan_id : bigint,
    borrower: `0x${string}`,
    lender: `0x${string}`,
    timestamp : bigint,
    current_debt : bigint,
    is_liquidated : boolean,
    total_debt_left : bigint,
};

export type LiquidateLoanResult = {
    loan_id : bigint,
    liquidator: `0x${string}`,
    timestamp : bigint,
    amount: bigint,
    eth_collateral_received : bigint,
};