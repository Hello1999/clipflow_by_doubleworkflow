package app.clipflow.escrow;

import app.clipflow.common.ApiException;
import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.time.OffsetDateTime;
import java.util.UUID;

@RestController
@RequestMapping("/api/v1/escrow")
public class EscrowController {

    private final GroupKeyEscrowRepository repo;

    public EscrowController(GroupKeyEscrowRepository repo) {
        this.repo = repo;
    }

    @PutMapping("/group-key")
    public EscrowRequest put(@AuthenticationPrincipal UUID accountId,
                             @Valid @RequestBody EscrowRequest req) {
        GroupKeyEscrow escrow = repo.findById(accountId).orElse(new GroupKeyEscrow());
        escrow.setAccountId(accountId);
        escrow.setCiphertext(req.ciphertext());
        escrow.setSalt(req.salt());
        escrow.setUpdatedAt(OffsetDateTime.now());
        repo.save(escrow);
        return req;
    }

    @GetMapping("/group-key")
    public EscrowRequest get(@AuthenticationPrincipal UUID accountId) {
        GroupKeyEscrow escrow = repo.findById(accountId)
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "escrow_not_found", "No group key found"));
        return new EscrowRequest(escrow.getCiphertext(), escrow.getSalt());
    }
}
