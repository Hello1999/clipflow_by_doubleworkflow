package app.clipflow.membership;

import java.time.OffsetDateTime;

public record MembershipResponse(boolean isPro, OffsetDateTime proExpiresAt, int maxDevices) {}
