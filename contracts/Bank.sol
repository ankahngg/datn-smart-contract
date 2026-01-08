// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";


contract Bank {

    // Lưu tỉ lệ chuyển đổi giữa USDC và ETH
    uint public USDC_TO_ETH_RATE = 1000; // 1 ETH = 1000 USDC

    // Lưu tỉ lệ loan với giá trị tài sản thế chấp tối đa
    uint public MAX_LOAN_TO_COLLATERAL = 70; // 70%

    // Lưu ngưỡng thanh lý
    uint public LIQUIDATION_THRESHOLD = 85; // 85%

    // Lưu tỉ lệ chiết khấu khi thanh lý thế chấp
    uint public LIQUIDATION_DISCOUNT_RATE = 8; // 8%

    // Lưu tỉ lệ chiết khấu khi trả sớm
    uint public PREPAY_DISCOUNT_RATE = 20; // 20%


    // Hồ sơ vay
    struct LoanApplication {
        uint id;
        address borrower_public_key;
        uint duration_in_months;
        uint interest_rate_per_month;
        uint credit_amount;
        uint eth_collateral_amount;
    }

    // Thông tin khoản vay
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
        uint last_payment_timestamp;
        uint credit_left;
        uint interest_left;
        bool is_liquidated;
        uint total_debt_left;
    }

    // Lưu trữ thông tin các đơn đăng ký vay
    LoanApplication[] public loanApplications;
    mapping(uint => uint) public loanApplicationsIndexMap; // map từ id đơn vay đến index trong mảng loanApplications
    function getLoanApplicationsCount() public view returns (uint) {
        return loanApplications.length - 1; // Trừ đi phần tử rỗng đầu tiên
    }

    // Lưu trữ thông tin các khoản vay của người dùng
    Loan[] public loans;
    mapping(uint => uint) public loansIndexMap; // map từ id khoản vay đến index trong mảng loans
    function getLoansCount() public view returns (uint) {
        return loans.length - 1; // Trừ đi phần tử rỗng đầu tiên
    }

    using SafeERC20 for IERC20; // Sử dụng SafeERC20

    // Hợp đồng token USDC
    IERC20 public usdcToken;

    // Bộ đếm ID cho đơn đăng ký vay và khoản vay
    uint public application_counter = 0;
    uint public loan_counter = 0;

    // Lưu trữ số dư USDC (Coin tự phát hành) của mỗi người dùng
    mapping(address => uint) public balancesUSDC;

    // Lưu trữ số dư ETH (Sử dụng làm thế chấp) của mỗi người dùng
    mapping(address => uint) public balancesETH;

    address public owner;


    // Lưu trữ thông tin người dùng
    mapping(address => User) public user;

    constructor() {
        owner = msg.sender;
        // 0x5FbDB2315678afecb367f032d93F642f64180aa3 - address test
        // 0xe7f1725E7734CE288F8367e1Bb143E90bb3F0512 - address local hardhat
        usdcToken = IERC20(address(0xe7f1725E7734CE288F8367e1Bb143E90bb3F0512)); // Địa chỉ hợp đồng USDC trên mạng chính Ethereum
        loanApplications.push(); // Đẩy một phần tử rỗng để tránh id = 0
        loans.push(); // Đẩy một phần tử rỗng để tránh id = 0
    }
    

    event DepositUSDC(address indexed user, uint amount);
    function depositUSDC(uint amount) external  {
        require(amount > 0, "Invalid amount");
        // User phải approve trước khi gọi hàm này
        usdcToken.safeTransferFrom(msg.sender, address(this), amount);
        balancesUSDC[msg.sender] += amount;
        emit DepositUSDC(msg.sender, amount);
    }
    event WithdrawUSDC(address indexed user, uint amount);
    function withdrawUSDC(uint amount) external {
        require(amount > 0, "Invalid amount");
        require(balancesUSDC[msg.sender] >= amount, "Not enough balance");
        balancesUSDC[msg.sender] -= amount;
        usdcToken.safeTransfer(msg.sender, amount);
        emit WithdrawUSDC(msg.sender, amount);
    }

    event DepositEther(address indexed user, uint amount);
    function depositEther() external payable {
        require(msg.value > 0, "Invalid amount");
        balancesETH[msg.sender] += msg.value;
        emit DepositEther(msg.sender, msg.value);
    }
    event WithdrawEther(address indexed user, uint amount);
    function withdrawEther(uint256 amount) external {
        require(amount > 0, "Invalid amount");
        require(balancesETH[msg.sender] >= amount, "Not enough balance");

        balancesETH[msg.sender] -= amount;

        (bool success, ) = payable(msg.sender).call{value: amount}("");
        require(success, "ETH transfer failed");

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
        balancesUSDC[payer] -= parseUSDC(1); // Giả sử phí là 1 USDC
        balancesUSDC[owner] += parseUSDC(1);
        emit CollectFees(payer, 1);
    }

    // event LoanApplicationCreated(
    //     uint id,
    //     address borrower_public_key,
    //     uint duration_in_months,
    //     uint interest_rate_per_month,
    //     uint credit_amount,
    //     uint eth_collateral_amount,
    // );
    function createLoanApplication(uint duration, uint interest_rate_per_month, uint credit_amount, uint eth_collateral_amount) public {
        // Kiểm tra người dùng có đủ số dư USDC để trả phí tạo đơn vay
        require(balancesUSDC[msg.sender] >= 1_000_000, "Insufficient USDC balance to create loan application");
        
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
        uint max_credit_amount = eth_collateral_amount * USDC_TO_ETH_RATE * MAX_LOAN_TO_COLLATERAL * 1e6 /  100 / 1e18;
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
        collectFees(msg.sender);

        // emit LoanApplicationCreated(
        //     application.id,
        //     application.borrower_public_key,
        //     application.duration_in_months,
        //     application.interest_rate_per_month,
        //     application.credit_amount,
        //     application.eth_collateral_amount
        // );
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
        uint interest = principal 
        * rate_per_month 
        * time_in_seconds 
        / 100 
        / 2592000; // 30 days = 2592000 seconds

        return interest;
    }

    function doTransferUSDC(address from, address to, uint amount) internal {
        require(balancesUSDC[from] >= amount, "Insufficient USDC balance for transfer");
        balancesUSDC[from] -= amount;
        balancesUSDC[to] += amount;
    }

    // event ApllyLoanApplication(
    //     uint id,
    //     address borrower_public_key,
    //     address lender_public_key,
    //     uint start_timestamp,
    //     uint duration_in_months,
    //     uint end_timestamp,
    //     uint interest_rate_per_month,
    //     uint credit_amount,
    //     uint eth_collateral_amount,
    //     string other_data,
    //     uint last_payment_timestamp,
    //     uint credit_left,
    //     bool is_liquidated,
    //     uint total_debt_left
    // );
    function applyLoanApplication(uint application_id) public {
        // Lấy index đơn vay từ id
        uint application_index = loanApplicationsIndexMap[application_id];
        require(application_index != 0, "Loan application does not exist");

        LoanApplication memory application = loanApplications[application_index];

        // Kiểm tra người apply không phải là borrower
        require(application.borrower_public_key != msg.sender, "Borrower cannot apply to own application");

        // Kiểm tra lender có đủ số dư USDC để cho vay + phí apply đơn vay
        require(balancesUSDC[msg.sender] >= application.credit_amount + parseUSDC(1), "Insufficient USDC balance to fund the loan");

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
            last_payment_timestamp: current_time,
            credit_left: application.credit_amount,
            interest_left: 0,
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

        // emit ApllyLoanApplication({
        //     id: newLoan.id,
        //     borrower_public_key: newLoan.borrower_public_key,
        //     lender_public_key: newLoan.lender_public_key,
        //     start_timestamp: newLoan.start_timestamp,
        //     duration_in_months: newLoan.duration_in_months,
        //     end_timestamp: newLoan.end_timestamp,
        //     interest_rate_per_month: newLoan.interest_rate_per_month,
        //     credit_amount: newLoan.credit_amount,
        //     eth_collateral_amount: newLoan.eth_collateral_amount,
        //     other_data: newLoan.other_data,
        //     last_payment_timestamp: newLoan.last_payment_timestamp,
        //     credit_left: newLoan.credit_left,
        //     is_liquidated: newLoan.is_liquidated,
        //     total_debt_left: newLoan.total_debt_left
        // });
    }

    event Debug(uint val);

    event EndPayLoan(
        uint indexed loan_id, 
        address indexed borrower,
        address indexed lender,
        uint start_timestamp,
        uint duration_in_months,
        uint end_timestamp,
        uint interest_rate_per_month,
        uint credit_amount,
        uint eth_collateral_amount,
        bool is_liquidated
    );
    event PayLoan(
        uint indexed loan_id, 
        address indexed borrower, 
        address indexed lender,
        uint timestamp,
        uint amount,
        uint credit_threshold,
        uint credit_before,
        uint interest_before,
        
        uint payment_type
    );
    function payLoan(uint loan_id, uint amount) public {
        // Kiểm tra loan_index hợp lệ
        // uint loan_index = loansIndexMap[loan_id];
        require(loansIndexMap[loan_id] != 0, "Invalid loan id");

        // Lấy khoản vay của borrower
        Loan storage loan = loans[loansIndexMap[loan_id]];

        // Kiểm tra loan chưa bị thanh lý
        require(loan.is_liquidated == false, "Loan has been liquidated");

        // Kiểm tra người trả nợ là borrower
        require(loan.borrower_public_key == msg.sender, "Only borrower can pay the loan");

        // Kiểm tra có đủ số dư USDC để trả nợ
        require(balancesUSDC[msg.sender] >= amount, "You do not have Insufficient USDC balance to pay the loan");
        
        // Kiểm tra thời gian vay chưa kết thúc
        uint current_time = block.timestamp; 
        require(current_time < loan.end_timestamp, "Loan duration has ended");
        // uint time_left = loan.end_timestamp - current_time;

        // Tính gốc ngưỡng hiện tại
        uint credit_threshold = loan.credit_amount / loan.duration_in_months * ((loan.end_timestamp - current_time) / (30 days) + 1);

        // Tính lãi suất ước tính theo giây
        uint estimate_interest = calInterest(loan.credit_left, loan.interest_rate_per_month, current_time - loan.last_payment_timestamp);
        emit Debug(estimate_interest);
        
        // Kiểm tra số tiền trả nợ có vượt gốc ngưỡng không
        if(amount > estimate_interest)
            require(loan.credit_left + estimate_interest >= credit_threshold + amount , "Payment exceeds credit threshold");

        /// Nếu trả nợ không vượt quá gốc ngưỡng thì chấp nhận trả nợ
        // Cập nhật lãi suất còn lại
        loan.interest_left += estimate_interest;

        uint interest_before = loan.interest_left;
        uint original_amount = amount;

        // Trả vào lãi suất trước
        if (amount >= loan.interest_left) {
            amount -= loan.interest_left;
            loan.interest_left = 0;
        } else {
            loan.interest_left -= amount;
            amount = 0;
        }

        // Trar trả vào gốc
        loan.credit_left -= amount;

        // Cập nhật thời gian trả nợ cuối cùng
        loan.last_payment_timestamp = current_time;

        // Trừ số dư USDC của borrower và cộng số dư USDC cho lender
        doTransferUSDC(msg.sender, loan.lender_public_key, original_amount);

        emit PayLoan(loan_id, msg.sender,loan.lender_public_key, current_time, original_amount, credit_threshold, loan.credit_left+amount, interest_before, 0);
        
        if(loan.credit_left == 0) {
           // Trả lại số dư ETH thế chấp
            balancesETH[loan.borrower_public_key] += loan.eth_collateral_amount;

            // Xóa khoản vay khỏi danh sách của borrower
            deleteLoan(loan.id, loansIndexMap[loan_id]);

            emit EndPayLoan(
                loan_id, 
                msg.sender, 
                loan.lender_public_key, 
                loan.start_timestamp,
                loan.duration_in_months,
                loan.end_timestamp,
                loan.interest_rate_per_month,
                loan.credit_amount,
                loan.eth_collateral_amount,
                loan.is_liquidated
            );
        }
    }

    function calPrepayAmount(Loan memory loan) internal returns (uint,uint) {
        // Kiểm tra thời gian vay chưa kết thúc
        uint current_time = block.timestamp;
        require(loan.end_timestamp > current_time, "Loan duration has ended");
        uint time_left = loan.end_timestamp - current_time;
        uint total_interest = 0;

        /// STEP1 : Tính số tiền để về gốc ngưỡng

        // Tính gốc ngưỡng hiện tại
        uint month_threshold = time_left / (30 days) + 1;
        uint credit_threshold = loan.credit_amount * month_threshold / loan.duration_in_months ;

        // Tính lãi suất ước tính
        uint estimate_interest = calInterest(loan.credit_left, loan.interest_rate_per_month, current_time - loan.last_payment_timestamp);
        loan.interest_left += estimate_interest;
        emit Debug(estimate_interest);

        // Tính số tiền cần trả để về ngưỡng
        uint amount_to_threshold = (loan.credit_left - credit_threshold) + loan.interest_left;
        total_interest += loan.interest_left;
        loan.interest_left = 0;

        /// STEP2 : Tính tổng lãi còn lại từ gốc ngưỡng đến hết hạn

        uint totalInterest = 0;
        // Tính lãi gốc ngưỡng 
        uint threshold_time_left = (loan.end_timestamp - (month_threshold-1) * 30 days) - current_time;
        totalInterest += calInterest(credit_threshold, loan.interest_rate_per_month, threshold_time_left);
        
        // Tính lãi các tháng còn lại
        uint months_left = month_threshold - 1;
        // Sử dụng công thức tổng lãi của dãy số cộng
        totalInterest += credit_threshold * months_left * loan.interest_rate_per_month / 100 / 2;

        total_interest += totalInterest;

        /// STEP3 : Tính tổng số tiền cần trả để tất toán khoản vay

        // Tính tổng số tiền cần trả để tất toán khoản vay
        uint total_payment = (amount_to_threshold + totalInterest + credit_threshold);
        emit Debug(total_payment);

        return (total_payment,total_interest);

        // return 0;
    }

    function payToThreshold(uint loan_id) public {
        // Kiểm tra loan_index hợp lệ
        uint loan_index = loansIndexMap[loan_id];
        require(loan_index != 0, "Invalid loan id");

        // Lấy khoản vay của borrower
        Loan storage loan = loans[loan_index];

         // Kiểm tra loan chưa bị thanh lý
        require(loan.is_liquidated == false, "Loan has been liquidated");

        // Kiểm tra người trả nợ là borrower
        require(loan.borrower_public_key == msg.sender, "Only borrower can pay the loan");

        // Kiểm tra thời gian vay chưa kết thúc
        uint current_time = block.timestamp;
        // uint time_left = loan.end_timestamp - current_time;
        require(loan.end_timestamp > current_time, "Loan duration has ended");

        // Tính gốc ngưỡng hiện tại
        uint credit_threshold = loan.credit_amount * ((loan.end_timestamp - current_time) / (30 days) + 1) / loan.duration_in_months ;

        // Tính lãi suất ước tính theo giây
        uint estimate_interest = calInterest(loan.credit_left, loan.interest_rate_per_month, current_time - loan.last_payment_timestamp);
        loan.interest_left += estimate_interest;

        // Tính số tiền cần trả để về ngưỡng
        uint amount_to_threshold = (loan.credit_left - credit_threshold) + loan.interest_left;

        // Kiểm tra có đủ số dư USDC để trả nợ
        require(balancesUSDC[msg.sender] >= amount_to_threshold, "You do not have Insufficient USDC balance to pay to threshold");    

        uint interest_before = loan.interest_left;
        uint credit_before = loan.credit_left;

        // Trả hết lãi suất còn lại
        loan.interest_left = 0;

        // Cập nhật số dư nợ còn lại
        loan.credit_left = credit_threshold;

        // Cập nhật thời gian trả nợ cuối cùng
        loan.last_payment_timestamp = current_time;

       // Trừ số dư USDC của borrower và cộng số dư USDC cho lender
        doTransferUSDC(msg.sender, loan.lender_public_key, amount_to_threshold);

        emit PayLoan(loan_id, msg.sender,loan.lender_public_key, current_time, amount_to_threshold, credit_threshold, credit_before, interest_before, 1);
    }

    function prePayLoan(uint loan_id) public {
         // Kiểm tra loan_index hợp lệ
        uint loan_index = loansIndexMap[loan_id];
        require(loan_index != 0, "Invalid loan id");

        // Lấy khoản vay của borrower
        Loan storage loan = loans[loan_index];

         // Kiểm tra loan chưa bị thanh lý
        require(loan.is_liquidated == false, "Loan has been liquidated");

        // Kiểm tra người trả nợ là borrower
        require(loan.borrower_public_key == msg.sender, "Only borrower can pay the loan");

        // Kiểm tra thời gian vay chưa kết thúc
        uint current_time = block.timestamp;
        require(loan.end_timestamp > current_time, "Loan duration has ended");

        // Tính tổng số tiền cần trả để tất toán khoản vay + giảm trừ chiết khấu trả sớm
        (uint total_payment, uint total_interest) = calPrepayAmount(loan);

        uint payment = total_payment - total_interest * PREPAY_DISCOUNT_RATE / 100;

        // Kiểm tra có đủ số dư USDC để trả nợ
        require(balancesUSDC[msg.sender] >= payment, "You do not have Insufficient USDC balance to prepay the loan");

        // Cập nhật số dư nợ còn lại
        loan.credit_left = 0;
        // Cập nhật thời gian trả nợ cuối cùng
        loan.last_payment_timestamp = current_time;

        // Trừ số dư USDC của borrower và cộng số dư USDC cho lender
        doTransferUSDC(msg.sender, loan.lender_public_key, payment);
        // Trả lại số dư ETH thế chấp
        balancesETH[loan.borrower_public_key] += loan.eth_collateral_amount;

        emit PayLoan(loan_id, msg.sender,loan.lender_public_key, current_time, payment ,0, total_payment-total_interest, total_interest-total_interest * PREPAY_DISCOUNT_RATE / 100, 2);

        emit EndPayLoan(
                loan_id, 
                msg.sender, 
                loan.lender_public_key, 
                loan.start_timestamp,
                loan.duration_in_months,
                loan.end_timestamp,
                loan.interest_rate_per_month,
                loan.credit_amount,
                loan.eth_collateral_amount,
                loan.is_liquidated
            );
            
        // Xóa khoản vay khỏi danh sách 
        deleteLoan(loan.id, loan_index);
    }

    event CheckLiquidation(
        uint indexed loan_id, 
        address indexed borrower, 
        address indexed lender,
        uint timestamp,
        uint current_debt,
        bool is_liquidated, 
        uint total_debt_left
    );
    function checkLiquidation(uint loan_id) public  {
        // Lấy index khoản vay từ id và kiểm tra hợp lệ
        uint loan_index = loansIndexMap[loan_id];
        require(loan_index != 0, "Invalid loan id");
       
        // Lấy khoản vay của borrower
        Loan storage loan = loans[loan_index];
      
        // Điều kiện thanh lý khoản vay
        // Có thể thanh lý nếu thời gian vay đã kết thúc mà borrower chưa trả nợ
        (uint total_payment, ) = calPrepayAmount(loan);
        uint current_time = block.timestamp;
        if(loan.end_timestamp < current_time && loan.credit_left > 0) {
            loan.is_liquidated = true;
            // Tính tổng dư nợ còn lại
            loan.total_debt_left = total_payment;

            loans[loan_index] = loan;
            emit CheckLiquidation(loan_id, loan.borrower_public_key,loan.lender_public_key, current_time,total_payment, loan.is_liquidated, loan.total_debt_left);
            return ;
        }

        // Có thể thanh lý nếu tỷ lệ dư nợ trên giá trị tài sản thế chấp vượt quá giới hạn thanh lý 
        uint collateral_value_in_USDC = loan.eth_collateral_amount * USDC_TO_ETH_RATE * 1e6 / 1e18;
        // uint debt_to_collateral_ratio = total_payment * 100 / collateral_value_in_USDC;
        if(total_payment * 100 >= LIQUIDATION_THRESHOLD * collateral_value_in_USDC) {
            loan.is_liquidated = true;
            // Tính tổng dư nợ còn lại
            loan.total_debt_left = total_payment;

            loans[loan_index] = loan;
            emit CheckLiquidation(loan_id, loan.borrower_public_key,loan.lender_public_key, current_time,total_payment, loan.is_liquidated, loan.total_debt_left);
            return ;
        }

        revert("Loan is not eligible for liquidation");
    }

    event LiquidateLoan(
        uint indexed loan_id, 
        address indexed liquidator, 
        uint timestamp,
        uint amount,
        uint eth_collateral_received,
        uint total_debt_before,
        uint eth_collateral_before
    );
    function liquidateLoan(uint loan_id, uint amount) public {
        // Kiểm tra số dư USDC của liquidator đủ để thanh lý
        require(amount > 0, "Invalid liquidation amount");
        require(balancesUSDC[msg.sender] >= amount, "Insufficient USDC balance to liquidate the loan");

        // Lấy index khoản vay từ id và kiểm tra hợp lệ
        uint loan_index = loansIndexMap[loan_id];
        require(loan_index != 0, "Invalid loan id");
       
        // Lấy khoản vay của borrower
        Loan storage loan = loans[loan_index];

        // Kiểm tra khoản vay đã bị thanh lý
        require(loan.is_liquidated == true, "Loan is not eligible for liquidation");

        // Kiểm tra số tiền thanh lý không vượt quá tổng dư nợ còn lại
        require(amount <= loan.total_debt_left, "Liquidation amount exceeds total debt left");
        
        uint current_time = block.timestamp;

        // Tính số dư ETH thế chấp được nhận sau khi chiết khấu
        uint eth_collateral_to_receive = amount * (100 + LIQUIDATION_DISCOUNT_RATE) * 1e18 / 100  / USDC_TO_ETH_RATE / 1e6;

        // Kiểm tra số dư ETH thế chấp của khoản vay đủ để thanh lý
        require(eth_collateral_to_receive <= loan.eth_collateral_amount, "Not enough ETH collateral in the loan to liquidate");

        // Cập nhật số dư ETH thế chấp của liquidator và khoản vay
        balancesETH[msg.sender] += eth_collateral_to_receive;
        loan.eth_collateral_amount -= eth_collateral_to_receive;

        // Trừ số dư USDC của liquidator và cộng số dư USDC cho lender
        doTransferUSDC(msg.sender, loan.lender_public_key, amount);
    
        // Cập nhật số dư nợ còn lại
        loan.total_debt_left -= amount;

        emit LiquidateLoan(loan_id, msg.sender, current_time, amount, eth_collateral_to_receive, loan.total_debt_left + amount, loan.eth_collateral_amount + eth_collateral_to_receive);
        
        if(loan.total_debt_left == 0 || loan.eth_collateral_amount == 0) {
            // Trả lại số dư ETH thế chấp còn lại (nếu có) cho borrower
            if(loan.eth_collateral_amount > 0) {
                balancesETH[loan.borrower_public_key] += loan.eth_collateral_amount;
            }
            
            emit EndPayLoan(
                loan_id, 
                loan.borrower_public_key,
                loan.lender_public_key,
                loan.start_timestamp,
                loan.duration_in_months,
                loan.end_timestamp,
                loan.interest_rate_per_month,
                loan.credit_amount,
                loan.eth_collateral_amount,
                loan.is_liquidated
            );
            // Xóa khoản vay khỏi danh sách 
            deleteLoan(loan.id, loan_index);
        }
    }
}
