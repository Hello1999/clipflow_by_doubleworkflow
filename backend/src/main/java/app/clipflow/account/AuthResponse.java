package app.clipflow.account;

import java.time.Instant;

public record AuthResponse(String token, Instant expiresAt) {}
