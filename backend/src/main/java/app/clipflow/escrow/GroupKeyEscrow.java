package app.clipflow.escrow;

import jakarta.persistence.*;
import java.time.OffsetDateTime;
import java.util.UUID;

@Entity
@Table(name = "group_key_escrow")
public class GroupKeyEscrow {

    @Id
    @Column(name = "account_id")
    private UUID accountId;

    @Column(nullable = false)
    private String ciphertext;

    @Column(nullable = false)
    private String salt;

    @Column(name = "updated_at", nullable = false)
    private OffsetDateTime updatedAt = OffsetDateTime.now();

    public UUID getAccountId() { return accountId; }
    public void setAccountId(UUID accountId) { this.accountId = accountId; }
    public String getCiphertext() { return ciphertext; }
    public void setCiphertext(String ciphertext) { this.ciphertext = ciphertext; }
    public String getSalt() { return salt; }
    public void setSalt(String salt) { this.salt = salt; }
    public OffsetDateTime getUpdatedAt() { return updatedAt; }
    public void setUpdatedAt(OffsetDateTime updatedAt) { this.updatedAt = updatedAt; }
}
