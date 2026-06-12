package app.clipflow.device;

import jakarta.validation.constraints.NotBlank;

public record DeviceRequest(
        @NotBlank String name,
        @NotBlank String platform,
        String publicKey
) {}
