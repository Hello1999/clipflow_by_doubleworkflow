package app.clipflow.relay;

import jakarta.persistence.*;
import java.time.OffsetDateTime;
import java.util.UUID;

@Entity
@Table(name = "relay_messages")
public class RelayMessage {

    @Id
    @GeneratedValue(strategy = GenerationType.UUID)
    private UUID id;

    @Column(name = "account_id", nullable = false)
    private UUID accountId;

    @Column(name = "to_device_id", nullable = false)
    private String toDeviceId;

    @Column(name = "frame_json", nullable = false, length = 1048576)
    private String frameJson;

    @Column(name = "expires_at", nullable = false)
    private OffsetDateTime expiresAt;

    @Column(name = "created_at", nullable = false)
    private OffsetDateTime createdAt = OffsetDateTime.now();

    public UUID getId() { return id; }
    public UUID getAccountId() { return accountId; }
    public void setAccountId(UUID accountId) { this.accountId = accountId; }
    public String getToDeviceId() { return toDeviceId; }
    public void setToDeviceId(String toDeviceId) { this.toDeviceId = toDeviceId; }
    public String getFrameJson() { return frameJson; }
    public void setFrameJson(String frameJson) { this.frameJson = frameJson; }
    public OffsetDateTime getExpiresAt() { return expiresAt; }
    public void setExpiresAt(OffsetDateTime expiresAt) { this.expiresAt = expiresAt; }
    public OffsetDateTime getCreatedAt() { return createdAt; }
}
