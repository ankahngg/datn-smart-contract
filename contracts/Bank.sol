// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";



contract Bank {

    // Lưu tỉ lệ chuyển đổi giữa USDC và ETH
    uint public USDC_TO_ETH_RATE = 1000; // 1 ETH = 1000 USDC

    // Lưu tỉ lệ loan với giá trị tài sản thế chấp tối đa
    uint public MAX_LOAN_TO_COLLATERAL = 70; // 70%

    // Lưu ngưỡng thanh lý
    uint public LIQUIDATION_THRESHOLD = 85; // 90%

    // Lưu tỉ lệ chiết khấu khi thanh lý thế chấp
    uint public LIQUIDATION_DISCOUNT_RATE = 8; // 10%

    // Lưu tỉ lệ chiết khấu khi trả sớm
    uint public PREPAY_DISCOUNT_RATE = 20; // 20%

    IERC20 public usdcToken;

    // Lưu trữ số dư USDC (Coin tự phát hành) của mỗi người dùng
    mapping(address => uint) public balancesUSDC;

    // Lưu trữ số dư ETH (Sử dụng làm thế chấp) của mỗi người dùng
    mapping(address => uint) public balancesETH;

    address public owner;
    constructor() {
        owner = msg.sender;
        usdcToken = IERC20(address(0x5FbDB2315678afecb367f032d93F642f64180aa3)); // Địa chỉ hợp đồng USDC trên mạng chính Ethereum
        loanApplications.push(); // Đẩy một phần tử rỗng để tránh id = 0
        loans.push(); // Đẩy một phần tử rỗng để tránh id = 0
    }

    // Lưu trữ thông tin người dùng
    mapping(address => User) public user;

    // Lưu trữ thông tin các đơn đăng ký vay
    LoanApplication[] public loanApplications;
    mapping(uint => uint) public loanApplicationsIndexMap; // map từ id đơn vay đến index trong mảng loanApplications

    // Lưu trữ thông tin các khoản vay của người dùng
    Loan[] public loans;
    mapping(uint => uint) public loansIndexMap; // map từ id khoản vay đến index trong mảng loans

    event DepositUSDC(address indexed user, uint amount);
    function depositUSDC(uint amount) external  {
        // User phải approve trước khi gọi hàm này
        require(usdcToken.transferFrom(msg.sender, address(this), amount), "Transfer failed");
        balancesUSDC[msg.sender] += amount;
        emit DepositUSDC(msg.sender, amount);
    }

    event WithdrawUSDC(address indexed user, uint amount);
    function withdrawUSDC(uint amount) external {
        require(balancesUSDC[msg.sender] >= amount, "Not enough balance");
        balancesUSDC[msg.sender] -= amount;
        require(usdcToken.transfer(msg.sender, amount), "Transfer failed");
        emit WithdrawUSDC(msg.sender, amount);
    }


    event DepositEther(address indexed user, uint amount);
    function depositEther() external payable {
        balancesETH[msg.sender] += msg.value;
        emit DepositEther(msg.sender, msg.value);
    }

    event WithdrawEther(address indexed user, uint amount);
    function withdrawEther(uint amount) external {
        require(balancesETH[msg.sender] >= amount, "Not enough balance");
        balancesETH[msg.sender] -= amount;
        // Chuyển ETH trở lại người dùng
        payable(msg.sender).transfer(amount);
        emit WithdrawEther(msg.sender, amount);
    }

    function getBalanceUSDC() external view returns (uint) {
        return balancesUSDC[msg.sender];
    }

    function getBalanceETH() external view returns (uint) {
        return balancesETH[msg.sender];
    }

    function getApplicationLoanIndex(uint application_id) external view returns (uint) {
        return loanApplicationsIndexMap[application_id];
    }

    function getLoanIndex(uint loan_id) external view returns (uint) {
        return loansIndexMap[loan_id];
    }


    struct User {
        string name;
        address user_public_key;
    }

    // Loan Application Structure
    struct LoanApplication {
        uint id;
        address borrower_public_key;
        uint duration_in_months;
        uint interest_rate_per_month;
        uint credit_amount;
        uint eth_collateral_amount;
        string other_data;
    }

    struct Loan {
        uint id;
        address borrower_public_key;
        address lender_public_key;
        uint start_timestamp;
        uint duration_in_months;
        uint end_timestamp;
        uint interest_rate_per_month;
        uint credit_amount;
        uint eth_collateral_amount;
        string other_data;
        uint last_payment_timestamp;
        uint credit_left;

        bool is_liquidated;
        uint total_debt_left;
    }

    uint public application_counter = 0;

    uint public loan_counter = 0;

    function parseUSDC(uint amount) internal pure returns (uint) {
        return amount * 1e6;
    }

    function parseETH(uint amount) internal pure returns (uint) {
        return amount * 1e18;
    }

    function formatUSDC(uint amount) internal pure returns (uint) {
        return amount / 1e6;
    }

    function formatETH(uint amount) internal pure returns (uint) {
        return amount / 1e18;
    }

    event CollectFees(address indexed payer, uint amount);
    function collectFees(address payer) internal {
        // Hàm này có thể được sử dụng để thu phí từ các giao dịch
        balancesUSDC[payer] -= 1; // Giả sử phí là 1 USDC
        balancesUSDC[owner] += 1;
        emit CollectFees(payer, 1);
    }

    event LoanApplicationCreated(
        uint id,
        address borrower_public_key,
        uint duration_in_months,
        uint interest_rate_per_month,
        uint credit_amount,
        uint eth_collateral_amount,
        string other_data
    );
    function createLoanApplication(uint duration, uint interest_rate_per_month, uint credit_amount, uint eth_collateral_amount) public {
        // Kiểm tra người dùng có đủ số dư USDC để trả phí tạo đơn vay
        require(balancesUSDC[msg.sender] >= 1, "Insufficient USDC balance to create loan application");
        
        // Kiểm tra người dùng có đủ số dư ETH thế chấp
        require(balancesETH[msg.sender] >= eth_collateral_amount, "Insufficient ETH balance for collateral");
        
        // kiểm tra duration ít nhất là 3 tháng
        require(duration >= 3, "Duration must be at least 3 months");

        // kiểm tra interest_rate > 0
        require(interest_rate_per_month > 0, "Interest rate must be greater than 0");

        // kiểm tra interest_rate < 10%
        require(interest_rate_per_month <= 5, "Interest rate must be less than or equal to 5%");

        // kiểm tra credit_amount lớn hơn 0
        require(credit_amount > 0, "Credit amount must be greater than 0");

        // kiểm tra credit_amount không vượt quá tỉ lệ LTV
        uint max_credit_amount = formatETH(eth_collateral_amount) * USDC_TO_ETH_RATE * 1e6* MAX_LOAN_TO_COLLATERAL / 100;
        require(credit_amount <= max_credit_amount, "Credit amount exceeds max");
        
        // Tạo đơn vay
        LoanApplication memory application;
        application.id = application_counter++;
        application.borrower_public_key = msg.sender;
        application.duration_in_months = duration;
        application.interest_rate_per_month = interest_rate_per_month;
        application.credit_amount = credit_amount;
        application.eth_collateral_amount = eth_collateral_amount;
        loanApplications.push(application);
        loanApplicationsIndexMap[application.id] = loanApplications.length - 1;

        // Trừ số dư ETH thế chấp
        balancesETH[msg.sender] -= eth_collateral_amount;

        // trừ chi phí tạo đơn vay (giả sử là 1 USDC)
        balancesUSDC[msg.sender] -= 1; 
        balancesUSDC[owner] += 1;

        emit LoanApplicationCreated(
            application.id,
            application.borrower_public_key,
            application.duration_in_months,
            application.interest_rate_per_month,
            application.credit_amount,
            application.eth_collateral_amount,
            application.other_data
        );
    }

    event CancelLoanApplication(uint indexed application_id,  address indexed borrower);
    function cancelLoanApplication(uint application_id) public {
        // Kiểm tra application_index hợp lệ
        uint application_index = loanApplicationsIndexMap[application_id];
        require(application_index != 0, "Invalid application id");

        LoanApplication memory application = loanApplications[application_index];

        // Kiểm tra người hủy là borrower
        require(application.borrower_public_key == msg.sender, "Only borrower can cancel the application");

        // Hoàn trả số dư ETH thế chấp
        balancesETH[msg.sender] += application.eth_collateral_amount;

        // Xóa đơn vay
        deleteLoanApplication(application_id,application_index);

        emit CancelLoanApplication(application_id, msg.sender);
    }


    function deleteLoanApplication(uint apllication_id, uint application_index) internal {
        // Xóa đơn vay khỏi danh sách
        loanApplications[application_index] = loanApplications[loanApplications.length - 1];
        loanApplications.pop();

        // Xóa mapping application cũ
        delete loanApplicationsIndexMap[apllication_id];

        // Cập nhật mapping cho đơn vay bị đổi vị trí (nếu có)
        if(application_index < loanApplications.length) {
            LoanApplication memory moved_application = loanApplications[application_index];
            loanApplicationsIndexMap[moved_application.id] = application_index;
        }
    }


    function deleteLoan(uint loan_id, uint loan_index) internal {
        // Xóa khoản vay khỏi danh sách
        loans[loan_index] = loans[loans.length - 1];
        loans.pop();

        // Xóa mapping khoản vay cũ
        delete loansIndexMap[loan_id];

        // Cập nhật mapping cho khoản vay bị đổi vị trí (nếu có)
        if(loan_index < loans.length) {
            Loan memory moved_loan = loans[loan_index];
            loansIndexMap[moved_loan.id] = loan_index;
        }
    }

    function calInterest(uint principal, uint rate_per_month, uint time_in_seconds) internal pure returns (uint) {
        // Lãi suất 1s = lãi suất tháng / (30 days * 24 hours * 60 minutes * 60 seconds)
        uint interest = principal * rate_per_month /  2592000 * time_in_seconds;
        return interest;
    }

    function doTransferUSDC(address from, address to, uint amount) internal {
        require(balancesUSDC[from] >= amount, "Insufficient USDC balance for transfer");
        balancesUSDC[from] -= amount;
        balancesUSDC[to] += amount;
    }

    event LoanApplied(
        Loan indexed loan
    );
    function applyLoanApplication(uint application_id) public {
        // Lấy index đơn vay từ id
        uint application_index = loanApplicationsIndexMap[application_id];
        require(application_index != 0, "Loan application does not exist");

        LoanApplication memory application = loanApplications[application_index];

        // Kiểm tra người apply không phải là borrower
        require(application.borrower_public_key != msg.sender, "Borrower cannot apply to own application");

        // Kiểm tra lender có đủ số dư USDC để cho vay
        require(balancesUSDC[msg.sender] >= application.credit_amount, "Insufficient USDC balance to fund the loan");

        uint current_time = block.timestamp;

        // Tạo khoản vay
        Loan memory newLoan = Loan({
            id: loan_counter++,
            borrower_public_key: application.borrower_public_key,
            lender_public_key: msg.sender,
            start_timestamp: current_time,
            duration_in_months: application.duration_in_months,
            end_timestamp: current_time + (application.duration_in_months * 30 days),
            interest_rate_per_month: application.interest_rate_per_month,
            credit_amount: application.credit_amount,
            eth_collateral_amount: application.eth_collateral_amount,
            other_data: application.other_data,
            last_payment_timestamp: current_time,
            credit_left: application.credit_amount,
            is_liquidated: false,
            total_debt_left: 0
        });

        // Ghi nhận khoản vay 
        loans.push(newLoan);
        loansIndexMap[newLoan.id] = loans.length - 1;

        // Chuyển tiền từ lender đến borrower
        doTransferUSDC(msg.sender, application.borrower_public_key, application.credit_amount);

        // Trừ chi phí apply đơn vay (giả sử là 1 USDC)
        collectFees(msg.sender);

        // Xóa đơn vay khỏi danh sách
        deleteLoanApplication(application_id, application_index);

        emit LoanApplied(newLoan);
    }

    event EndPayLoan(
        uint indexed loan_id, 
        address indexed borrower,
        uint timestamp
    );
    event PayLoan(
        uint indexed loan_id, 
        address indexed borrower, 
        uint timestamp,
        uint amount,
        uint residual_amount,
        uint credit_threshold,
        uint credit_left

    );
    function payLoan(uint loan_id, uint amount) public {
        // Kiểm tra loan_index hợp lệ
        uint loan_index = loansIndexMap[loan_id];
        require(loan_index != 0, "Invalid loan id");

        // Lấy khoản vay của borrower
        Loan memory loan = loans[loan_index];

        // Kiểm tra loan chưa bị thanh lý
        require(loan.is_liquidated == false, "Loan has been liquidated");

        // Kiểm tra người trả nợ là borrower
        require(loan.borrower_public_key == msg.sender, "Only borrower can pay the loan");

        // Kiểm tra có đủ số dư USDC để trả nợ
        require(balancesUSDC[msg.sender] >= amount, "You do not have Insufficient USDC balance to pay the loan");
        
        // Kiểm tra thời gian vay chưa kết thúc
        uint current_time = block.timestamp;
        uint time_left = loan.end_timestamp - current_time;
        require(time_left > 0, "Loan duration has ended");

        // Tính gốc ngưỡng hiện tại
        uint credit_threshold = loan.credit_amount / loan.duration_in_months * (time_left / (30 days) + 1);

        // Tính lãi suất ước tính theo giây
        uint estimate_interest = calInterest(loan.credit_left, loan.interest_rate_per_month, current_time - loan.last_payment_timestamp);

        // Tính số tiền trả nợ sau khi trừ lãi suất
        uint pay_after_interest = amount - estimate_interest;

        // Kiểm tra số tiền trả nợ với gốc ngưỡng
        if(loan.credit_left - pay_after_interest >= credit_threshold) {
            /// Nếu trả nợ không vượt quá gốc ngưỡng thì chấp nhận
            // Cập nhật số dư nợ còn lại
            loan.credit_left -= pay_after_interest;

            // Cập nhật thời gian trả nợ cuối cùng
            loan.last_payment_timestamp = current_time;

            // Trừ số dư USDC của borrower và cộng số dư USDC cho lender
            doTransferUSDC(msg.sender, loan.lender_public_key, amount);

            emit PayLoan(loan_id, msg.sender, current_time, amount, 0, credit_threshold, loan.credit_left);
        } else {
            /// Nếu trả nợ vượt quá gốc ngưỡng thì chỉ chấp nhận trả đến gốc ngưỡng
            uint acceptable_payment = loan.credit_left - credit_threshold + estimate_interest;
           
            // Cập nhật số dư nợ còn lại
            loan.credit_left = credit_threshold;

            // Cập nhật thời gian trả nợ cuối cùng
            loan.last_payment_timestamp = current_time;

            // Trừ số dư USDC của borrower và cộng số dư USDC cho lender
            doTransferUSDC(msg.sender, loan.lender_public_key, acceptable_payment);

            emit PayLoan(loan_id, msg.sender, current_time, acceptable_payment, amount - acceptable_payment, credit_threshold, loan.credit_left);
        }

        if(loan.credit_left == 0) {
           // Trả lại số dư ETH thế chấp
            balancesETH[loan.borrower_public_key] += loan.eth_collateral_amount;

            // Xóa khoản vay khỏi danh sách của borrower
            deleteLoan(loan.id, loan_index);

            emit EndPayLoan(loan_id, msg.sender, current_time);
        }
    }

    event PayToThreshold(
        uint indexed loan_id, 
        address indexed borrower, 
        uint timestamp,
        uint amount,
        uint credit_threshold,
        uint credit_left
    );
    function payToThreshold(uint loan_id) public {
        // Kiểm tra loan_index hợp lệ
        uint loan_index = loansIndexMap[loan_id];
        require(loan_index != 0, "Invalid loan id");

        // Lấy khoản vay của borrower
        Loan memory loan = loans[loan_index];

         // Kiểm tra loan chưa bị thanh lý
        require(loan.is_liquidated == false, "Loan has been liquidated");

        // Kiểm tra người trả nợ là borrower
        require(loan.borrower_public_key == msg.sender, "Only borrower can pay the loan");

        // Kiểm tra thời gian vay chưa kết thúc
        uint current_time = block.timestamp;
        uint time_left = loan.end_timestamp - current_time;
        require(time_left > 0, "Loan duration has ended");

        // Tính gốc ngưỡng hiện tại
        uint credit_threshold = loan.credit_amount / loan.duration_in_months * (time_left / (30 days) + 1);

        // Tính lãi suất ước tính theo giây
        uint estimate_interest = calInterest(loan.credit_left, loan.interest_rate_per_month, current_time - loan.last_payment_timestamp);

        // Tính số tiền cần trả để về ngưỡng
        uint amount_to_threshold = (loan.credit_left - credit_threshold) + estimate_interest;

        // Kiểm tra có đủ số dư USDC để trả nợ
        require(balancesUSDC[msg.sender] >= amount_to_threshold, "You do not have Insufficient USDC balance to pay to threshold");    

        // Cập nhật số dư nợ còn lại
        loan.credit_left = credit_threshold;

        // Cập nhật thời gian trả nợ cuối cùng
        loan.last_payment_timestamp = current_time;

       // Trừ số dư USDC của borrower và cộng số dư USDC cho lender
        doTransferUSDC(msg.sender, loan.lender_public_key, amount_to_threshold);

        emit PayToThreshold(loan_id, msg.sender, current_time, amount_to_threshold, credit_threshold, loan.credit_left);
    }

    function calPrepayAmount(Loan memory loan) internal view returns (uint) {
        // Kiểm tra thời gian vay chưa kết thúc
        uint current_time = block.timestamp;
        uint time_left = loan.end_timestamp - current_time;
        require(time_left > 0, "Loan duration has ended");

        /// STEP1 : Tính số tiền để về gốc ngưỡng

        // Tính gốc ngưỡng hiện tại
        uint credit_threshold = loan.credit_amount / loan.duration_in_months * (time_left / (30 days) + 1);

        // Tính lãi suất ước tính
        uint estimate_interest = calInterest(loan.credit_left, loan.interest_rate_per_month, current_time - loan.last_payment_timestamp);

        // Tính số tiền cần trả để về ngưỡng
        uint amount_to_threshold = (loan.credit_left - credit_threshold) + estimate_interest;

        /// STEP2 : Tính tổng lãi còn lại từ gốc ngưỡng đến hết hạn

        uint totalInterest = 0;
        // Tính lãi gốc ngưỡng 
        uint threshold_time_left = (loan.end_timestamp - current_time) % (30 days);
        totalInterest += calInterest(credit_threshold, loan.interest_rate_per_month, threshold_time_left);

        // Tính lãi các tháng còn lại
        uint months_left = time_left / (30 days);
        // Sử dụng công thức tổng lãi của dãy số cộng
        totalInterest += loan.credit_amount / loan.duration_in_months * loan.interest_rate_per_month * months_left * (months_left + 1) / 2;

        /// STEP3 : Tính tổng số tiền cần trả để tất toán khoản vay

        // Tính tổng số tiền cần trả để tất toán khoản vay
        uint total_payment = (amount_to_threshold + totalInterest + credit_threshold);

        return total_payment;
    }

    event PrePayLoan(
        uint indexed loan_id, 
        address indexed borrower, 
        uint timestamp,
        uint total_payment
    );
    function prePayLoan(uint loan_id) public {
         // Kiểm tra loan_index hợp lệ
        uint loan_index = loansIndexMap[loan_id];
        require(loan_index != 0, "Invalid loan id");

        // Lấy khoản vay của borrower
        Loan memory loan = loans[loan_index];

         // Kiểm tra loan chưa bị thanh lý
        require(loan.is_liquidated == false, "Loan has been liquidated");

        // Kiểm tra người trả nợ là borrower
        require(loan.borrower_public_key == msg.sender, "Only borrower can pay the loan");

        // Kiểm tra thời gian vay chưa kết thúc
        uint current_time = block.timestamp;
        uint time_left = loan.end_timestamp - current_time;
        require(time_left > 0, "Loan duration has ended");

        // Tính tổng số tiền cần trả để tất toán khoản vay + giảm trừ chiết khấu trả sớm
        uint total_payment = calPrepayAmount(loan) * (100 - PREPAY_DISCOUNT_RATE) / 100;

        // Kiểm tra có đủ số dư USDC để trả nợ
        require(balancesUSDC[msg.sender] >= total_payment, "You do not have Insufficient USDC balance to prepay the loan");

        // Cập nhật số dư nợ còn lại
        loan.credit_left = 0;
        // Cập nhật thời gian trả nợ cuối cùng
        loan.last_payment_timestamp = current_time;

        // Trừ số dư USDC của borrower và cộng số dư USDC cho lender
        doTransferUSDC(msg.sender, loan.lender_public_key, total_payment);
        // Trả lại số dư ETH thế chấp
        balancesETH[loan.borrower_public_key] += loan.eth_collateral_amount;

        // Xóa khoản vay khỏi danh sách 
        deleteLoan(loan.id, loan_index);

        emit PrePayLoan(loan_id, msg.sender, current_time, total_payment);
        emit EndPayLoan(loan_id, msg.sender, current_time);
    }


    event CheckLiquidation(
        uint indexed loan_id, 
        address indexed borrower, 
        uint timestamp,
        bool is_liquidated,
        uint total_debt_left
    );
    function checkLiquidation(uint loan_id) public view {
        // Lấy index khoản vay từ id và kiểm tra hợp lệ
        uint loan_index = loansIndexMap[loan_id];
        require(loan_index != 0, "Invalid loan id");
       
        // Lấy khoản vay của borrower
        Loan memory loan = loans[loan_index];
      
        // Điều kiện thanh lý khoản vay
        // Có thể thanh lý nếu thời gian vay đã kết thúc mà borrower chưa trả nợ
        uint current_time = block.timestamp;
        uint time_left = loan.end_timestamp - current_time;
        if(time_left <= 0 && loan.credit_left > 0) {
            loan.is_liquidated = true;
            // Tính tổng dư nợ còn lại
            loan.total_debt_left = calPrepayAmount(loan);
            return ;
        }

        // Có thể thanh lý nếu tỷ lệ dư nợ trên giá trị tài sản thế chấp vượt quá giới hạn thanh lý 
        uint total_payment = calPrepayAmount(loan);
        uint collateral_value_in_USDC = loan.eth_collateral_amount * USDC_TO_ETH_RATE;
        uint debt_to_collateral_ratio = total_payment * 100 / collateral_value_in_USDC;
        if(debt_to_collateral_ratio >= LIQUIDATION_THRESHOLD) {
            loan.is_liquidated = true;
            // Tính tổng dư nợ còn lại
            loan.total_debt_left = total_payment;
            return ;
        }
    }

    event LiquidateLoan(
        uint indexed loan_id, 
        address indexed liquidator, 
        uint timestamp,
        uint amount,
        uint eth_collateral_received
    );

    function liquidateLoan(uint loan_id, uint amount) public {
        // Kiểm tra số dư USDC của liquidator đủ để thanh lý
        require(balancesUSDC[msg.sender] >= amount, "Insufficient USDC balance to liquidate the loan");

        // Lấy index khoản vay từ id và kiểm tra hợp lệ
        uint loan_index = loansIndexMap[loan_id];
        require(loan_index != 0, "Invalid loan id");
       
        // Lấy khoản vay của borrower
        Loan memory loan = loans[loan_index];

        // Kiểm tra khoản vay đã bị thanh lý
        require(loan.is_liquidated == true, "Loan is not eligible for liquidation");

        uint current_time = block.timestamp;

        uint acceptable_amount = amount;
        if(acceptable_amount > loan.total_debt_left) {
            acceptable_amount = loan.total_debt_left;
        }

        uint max_eth_loan_value = loan.eth_collateral_amount * USDC_TO_ETH_RATE * (100 - LIQUIDATION_DISCOUNT_RATE) / 100;
        if(acceptable_amount > max_eth_loan_value) {
            acceptable_amount = max_eth_loan_value;
        }

        // Tính số dư ETH thế chấp được nhận sau khi chiết khấu
        uint eth_collateral_to_receive = acceptable_amount * (100 - LIQUIDATION_DISCOUNT_RATE) / 100 / USDC_TO_ETH_RATE;

        // Cập nhật số dư ETH thế chấp của liquidator và khoản vay
        balancesETH[msg.sender] += eth_collateral_to_receive;
        loan.eth_collateral_amount -= eth_collateral_to_receive;

        // Cập nhật số dư nợ còn lại
        loan.total_debt_left -= acceptable_amount;

        // Trừ số dư USDC của liquidator và cộng số dư USDC cho lender
        doTransferUSDC(msg.sender, loan.lender_public_key, acceptable_amount);

        emit LiquidateLoan(loan_id, msg.sender, current_time, acceptable_amount, eth_collateral_to_receive);
        
        if(loan.total_debt_left == 0 || loan.eth_collateral_amount == 0) {
            // Trả lại số dư ETH thế chấp còn lại (nếu có) cho borrower
            if(loan.eth_collateral_amount > 0) {
                balancesETH[loan.borrower_public_key] += loan.eth_collateral_amount;
            }
            
            // Xóa khoản vay khỏi danh sách 
            deleteLoan(loan.id, loan_index);
            emit EndPayLoan(loan_id, loan.borrower_public_key, current_time);
        }


    }
}
