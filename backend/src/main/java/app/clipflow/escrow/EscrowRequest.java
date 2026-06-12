package app.clipflow.escrow;

import jakarta.validation.constraints.NotBlank;

public record EscrowRequest(@NotBlank String ciphertext, @NotBlank String salt) {}
