package app.clipflow.account;

import jakarta.persistence.*;
import java.time.OffsetDateTime;
import java.util.UUID;

@Entity
@Table(name = "accounts")
public class Account {

    @Id
    @GeneratedValue(strategy = GenerationType.UUID)
    private UUID id;

    @Column(nullable = false, unique = true)
    private String email;

    @Column(name = "password_hash", nullable = false)
    private String passwordHash;

    @Column(name = "is_pro", nullable = false)
    private boolean isPro = false;

    @Column(name = "pro_expires_at")
    private OffsetDateTime proExpiresAt;

    @Column(name = "created_at", nullable = false)
    private OffsetDateTime createdAt = OffsetDateTime.now();

    public UUID getId() { return id; }
    public String getEmail() { return email; }
    public void setEmail(String email) { this.email = email; }
    public String getPasswordHash() { return passwordHash; }
    public void setPasswordHash(String passwordHash) { this.passwordHash = passwordHash; }
    public boolean isPro() { return isPro; }
    public void setPro(boolean pro) { isPro = pro; }
    public OffsetDateTime getProExpiresAt() { return proExpiresAt; }
    public OffsetDateTime getCreatedAt() { return createdAt; }
}
