package app.clipflow.account;

import app.clipflow.common.ApiException;
import app.clipflow.security.JwtService;
import org.springframework.http.HttpStatus;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;

import java.time.Instant;

@Service
public class AccountService {

    private final AccountRepository repo;
    private final PasswordEncoder encoder;
    private final JwtService jwtService;

    public AccountService(AccountRepository repo, PasswordEncoder encoder, JwtService jwtService) {
        this.repo = repo;
        this.encoder = encoder;
        this.jwtService = jwtService;
    }

    public AuthResponse register(RegisterRequest req) {
        if (repo.existsByEmail(req.email())) {
            throw new ApiException(HttpStatus.CONFLICT, "email_taken", "Email already registered");
        }
        Account account = new Account();
        account.setEmail(req.email().toLowerCase().strip());
        account.setPasswordHash(encoder.encode(req.password()));
        repo.save(account);
        return buildResponse(account);
    }

    public AuthResponse login(LoginRequest req) {
        Account account = repo.findByEmail(req.email().toLowerCase().strip())
                .orElseThrow(() -> new ApiException(HttpStatus.UNAUTHORIZED, "invalid_credentials", "Invalid email or password"));
        if (!encoder.matches(req.password(), account.getPasswordHash())) {
            throw new ApiException(HttpStatus.UNAUTHORIZED, "invalid_credentials", "Invalid email or password");
        }
        return buildResponse(account);
    }

    AuthResponse buildResponse(Account account) {
        String token = jwtService.generate(account.getId(), account.isPro());
        Instant expiresAt = Instant.now().plusMillis(jwtService.getExpirationMs());
        return new AuthResponse(token, expiresAt);
    }

    public Account findByEmail(String email) {
        return repo.findByEmail(email.toLowerCase().strip())
                .orElseThrow(() -> new ApiException(
                        HttpStatus.NOT_FOUND,
                        "account_not_found", "Account not found"));
    }
}
