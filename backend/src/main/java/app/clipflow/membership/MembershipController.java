package app.clipflow.membership;

import app.clipflow.account.Account;
import app.clipflow.account.AccountRepository;
import app.clipflow.common.ApiException;
import app.clipflow.common.config.DeviceProperties;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import java.util.UUID;

@RestController
@RequestMapping("/api/v1/membership")
public class MembershipController {

    private final AccountRepository accountRepo;
    private final DeviceProperties props;

    public MembershipController(AccountRepository accountRepo, DeviceProperties props) {
        this.accountRepo = accountRepo;
        this.props = props;
    }

    @GetMapping
    public MembershipResponse get(@AuthenticationPrincipal UUID accountId) {
        Account account = accountRepo.findById(accountId)
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "account_not_found", "Account not found"));
        int maxDevices = account.isPro() ? props.getMaxPro() : props.getMaxFree();
        return new MembershipResponse(account.isPro(), account.getProExpiresAt(), maxDevices);
    }
}
