# ClipFlow — Plan 1: 后端基础

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 搭建 ClipFlow Spring Boot 后端，包含账号鉴权、设备管理、会员信息、零知识密钥托管，覆盖完整测试套件与 Docker 部署配置。

**Architecture:** Spring Boot 3.3.5 / Java 21 / Maven，RESTful API 前缀 `/api/v1`，JWT 无状态鉴权。测试用 H2（PostgreSQL 兼容模式 + Flyway），开发/生产用真实 PostgreSQL 16。服务端对所有密文零感知。

**Tech Stack:** Spring Boot 3.3.5, Java 21 (Temurin), jjwt 0.12.6, Flyway 10, PostgreSQL 16, H2 (测试), Docker Compose, JUnit 5 + MockMvc

> ⚠️ **环境警告（必读）：** 此机器默认 JDK 是 25，与 Spring Boot 3.3.5 不兼容（byte-buddy/Hibernate 会崩）。Temurin 21 已解包到 `/Users/yanwenjie/.jdks/temurin-21`。**所有 `./mvnw` 命令必须加前缀：**
> ```bash
> JAVA_HOME=/Users/yanwenjie/.jdks/temurin-21 ./mvnw ...
> ```
> 在 `backend/` 目录下执行。

---

## 文件结构

```
backend/
├── pom.xml
├── docker-compose.yml
├── .mvn/wrapper/maven-wrapper.properties
├── mvnw  (chmod +x)
├── src/main/java/app/clipflow/
│   ├── ClipflowApplication.java
│   ├── account/
│   │   ├── Account.java
│   │   ├── AccountRepository.java
│   │   ├── AccountService.java
│   │   ├── AuthController.java
│   │   ├── RegisterRequest.java
│   │   ├── LoginRequest.java
│   │   └── AuthResponse.java
│   ├── device/
│   │   ├── Device.java
│   │   ├── DeviceRepository.java
│   │   ├── DeviceService.java
│   │   ├── DeviceController.java
│   │   └── DeviceRequest.java
│   ├── membership/
│   │   ├── MembershipResponse.java
│   │   └── MembershipController.java
│   ├── escrow/
│   │   ├── GroupKeyEscrow.java
│   │   ├── GroupKeyEscrowRepository.java
│   │   ├── EscrowRequest.java
│   │   └── EscrowController.java
│   ├── security/
│   │   ├── JwtService.java
│   │   └── JwtAuthFilter.java
│   └── common/
│       ├── ApiException.java
│       ├── GlobalExceptionHandler.java
│       └── config/
│           ├── JwtProperties.java
│           ├── DeviceProperties.java
│           └── SecurityConfig.java
├── src/main/resources/
│   ├── application.yml
│   └── db/migration/
│       ├── V1__create_accounts.sql
│       ├── V2__create_devices.sql
│       └── V3__create_escrow.sql
└── src/test/
    ├── java/app/clipflow/
    │   ├── account/AuthControllerTest.java
    │   ├── device/DeviceControllerTest.java
    │   ├── membership/MembershipControllerTest.java
    │   └── escrow/EscrowControllerTest.java
    └── resources/application-test.yml
```

---

## Task 1: 项目骨架

**Files:**
- Create: `backend/pom.xml`
- Create: `backend/src/main/java/app/clipflow/ClipflowApplication.java`
- Create: `backend/src/main/resources/application.yml`
- Create: `backend/src/test/resources/application-test.yml`

- [ ] **Step 1: 从 Spring Initializr 生成项目骨架**

访问 https://start.spring.io 或运行：
```bash
curl -o backend.zip "https://start.spring.io/starter.zip?\
type=maven-project&language=java&bootVersion=3.3.5\
&groupId=app.clipflow&artifactId=clipflow-backend\
&javaVersion=21\
&dependencies=web,security,data-jpa,validation,flyway,postgresql,h2" \
  && unzip backend.zip -d backend && rm backend.zip
```
若无网络，手动建目录：
```bash
mkdir -p backend/src/main/java/app/clipflow
mkdir -p backend/src/main/resources/db/migration
mkdir -p backend/src/test/java/app/clipflow
mkdir -p backend/src/test/resources
mkdir -p backend/.mvn/wrapper
```

- [ ] **Step 2: 替换 `backend/pom.xml`**

```xml
<?xml version="1.0" encoding="UTF-8"?>
<project xmlns="http://maven.apache.org/POM/4.0.0"
         xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"
         xsi:schemaLocation="http://maven.apache.org/POM/4.0.0 https://maven.apache.org/xsd/maven-4.0.0.xsd">
  <modelVersion>4.0.0</modelVersion>
  <parent>
    <groupId>org.springframework.boot</groupId>
    <artifactId>spring-boot-starter-parent</artifactId>
    <version>3.3.5</version>
    <relativePath/>
  </parent>
  <groupId>app.clipflow</groupId>
  <artifactId>clipflow-backend</artifactId>
  <version>0.0.1-SNAPSHOT</version>
  <name>clipflow-backend</name>

  <properties>
    <java.version>21</java.version>
    <jjwt.version>0.12.6</jjwt.version>
  </properties>

  <dependencies>
    <dependency>
      <groupId>org.springframework.boot</groupId>
      <artifactId>spring-boot-starter-web</artifactId>
    </dependency>
    <dependency>
      <groupId>org.springframework.boot</groupId>
      <artifactId>spring-boot-starter-security</artifactId>
    </dependency>
    <dependency>
      <groupId>org.springframework.boot</groupId>
      <artifactId>spring-boot-starter-data-jpa</artifactId>
    </dependency>
    <dependency>
      <groupId>org.springframework.boot</groupId>
      <artifactId>spring-boot-starter-validation</artifactId>
    </dependency>
    <dependency>
      <groupId>org.flywaydb</groupId>
      <artifactId>flyway-core</artifactId>
    </dependency>
    <dependency>
      <groupId>org.flywaydb</groupId>
      <artifactId>flyway-database-postgresql</artifactId>
    </dependency>
    <dependency>
      <groupId>org.postgresql</groupId>
      <artifactId>postgresql</artifactId>
      <scope>runtime</scope>
    </dependency>
    <dependency>
      <groupId>com.h2database</groupId>
      <artifactId>h2</artifactId>
      <scope>runtime</scope>
    </dependency>
    <dependency>
      <groupId>io.jsonwebtoken</groupId>
      <artifactId>jjwt-api</artifactId>
      <version>${jjwt.version}</version>
    </dependency>
    <dependency>
      <groupId>io.jsonwebtoken</groupId>
      <artifactId>jjwt-impl</artifactId>
      <version>${jjwt.version}</version>
      <scope>runtime</scope>
    </dependency>
    <dependency>
      <groupId>io.jsonwebtoken</groupId>
      <artifactId>jjwt-jackson</artifactId>
      <version>${jjwt.version}</version>
      <scope>runtime</scope>
    </dependency>
    <dependency>
      <groupId>org.springframework.boot</groupId>
      <artifactId>spring-boot-starter-test</artifactId>
      <scope>test</scope>
    </dependency>
    <dependency>
      <groupId>org.springframework.security</groupId>
      <artifactId>spring-security-test</artifactId>
      <scope>test</scope>
    </dependency>
  </dependencies>

  <build>
    <plugins>
      <plugin>
        <groupId>org.springframework.boot</groupId>
        <artifactId>spring-boot-maven-plugin</artifactId>
      </plugin>
    </plugins>
  </build>
</project>
```

- [ ] **Step 3: 创建 `backend/src/main/java/app/clipflow/ClipflowApplication.java`**

```java
package app.clipflow;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.boot.autoconfigure.security.servlet.UserDetailsServiceAutoConfiguration;

@SpringBootApplication(exclude = UserDetailsServiceAutoConfiguration.class)
public class ClipflowApplication {
    public static void main(String[] args) {
        SpringApplication.run(ClipflowApplication.class, args);
    }
}
```

- [ ] **Step 4: 创建 `backend/src/main/resources/application.yml`**

```yaml
spring:
  application:
    name: clipflow
  datasource:
    url: jdbc:postgresql://localhost:5432/clipflow
    username: clipflow
    password: clipflow
  jpa:
    hibernate:
      ddl-auto: validate
    properties:
      hibernate:
        dialect: org.hibernate.dialect.PostgreSQLDialect
        jdbc:
          time_zone: UTC
  flyway:
    enabled: true

clipflow:
  jwt:
    secret: ${JWT_SECRET:dev-secret-must-be-at-least-32-characters-long-change-me}
    expiration-ms: 3600000
  device:
    max-free: 3
    max-pro: 10

server:
  port: 8080
```

- [ ] **Step 5: 创建 `backend/src/test/resources/application-test.yml`**

```yaml
spring:
  datasource:
    url: jdbc:h2:mem:testdb;MODE=PostgreSQL;DATABASE_TO_LOWER=TRUE;DEFAULT_NULL_ORDERING=HIGH
    driver-class-name: org.h2.Driver
    username: sa
    password:
  jpa:
    hibernate:
      ddl-auto: validate
    properties:
      hibernate:
        dialect: org.hibernate.dialect.H2Dialect
  flyway:
    enabled: true

clipflow:
  jwt:
    secret: test-secret-must-be-at-least-32-characters-long
    expiration-ms: 3600000
  device:
    max-free: 3
    max-pro: 10
```

- [ ] **Step 6: 验证项目能编译**

```bash
cd backend
JAVA_HOME=/Users/yanwenjie/.jdks/temurin-21 ./mvnw validate
```
Expected: `BUILD SUCCESS`

- [ ] **Step 7: Commit**

```bash
git add backend/
git commit -m "feat(backend): bootstrap spring boot project skeleton"
```

---

## Task 2: Flyway 数据库迁移

**Files:**
- Create: `backend/src/main/resources/db/migration/V1__create_accounts.sql`
- Create: `backend/src/main/resources/db/migration/V2__create_devices.sql`
- Create: `backend/src/main/resources/db/migration/V3__create_escrow.sql`

> ⚠️ 迁移中**禁用 `timestamptz`**（H2 不识别），必须写完整的 `TIMESTAMP WITH TIME ZONE`。

- [ ] **Step 1: 创建 `V1__create_accounts.sql`**

```sql
CREATE TABLE accounts (
    id          UUID         PRIMARY KEY DEFAULT gen_random_uuid(),
    email       VARCHAR(255) NOT NULL UNIQUE,
    password_hash VARCHAR(255) NOT NULL,
    is_pro      BOOLEAN      NOT NULL DEFAULT FALSE,
    pro_expires_at TIMESTAMP WITH TIME ZONE,
    created_at  TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW()
);
```

- [ ] **Step 2: 创建 `V2__create_devices.sql`**

```sql
CREATE TABLE devices (
    id          UUID         PRIMARY KEY DEFAULT gen_random_uuid(),
    account_id  UUID         NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
    name        VARCHAR(255) NOT NULL,
    platform    VARCHAR(50)  NOT NULL,
    public_key  TEXT,
    last_seen_at TIMESTAMP WITH TIME ZONE,
    created_at  TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_devices_account_id ON devices(account_id);
```

- [ ] **Step 3: 创建 `V3__create_escrow.sql`**

```sql
CREATE TABLE group_key_escrow (
    account_id  UUID  PRIMARY KEY REFERENCES accounts(id) ON DELETE CASCADE,
    ciphertext  TEXT  NOT NULL,
    salt        TEXT  NOT NULL,
    updated_at  TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW()
);
```

> 注意：Flyway 迁移正确性将由 Task 5 的 `AuthControllerTest`（`@SpringBootTest @ActiveProfiles("test")`）自动验证——若迁移有问题，那里会最先报 schema validation error。此处不单独写 smoke test（需要全部 Bean 才能启动 Spring context，而 SecurityConfig/JwtFilter 还未创建）。

- [ ] **Step 4: Commit**

```bash
git add backend/src/main/resources/db/migration/ backend/src/test/java/app/clipflow/MigrationSmokeTest.java
git commit -m "feat(backend): add flyway migrations for accounts, devices, escrow"
```

---

## Task 3: JWT 配置与服务

**Files:**
- Create: `backend/src/main/java/app/clipflow/common/config/JwtProperties.java`
- Create: `backend/src/main/java/app/clipflow/common/config/DeviceProperties.java`
- Create: `backend/src/main/java/app/clipflow/security/JwtService.java`

- [ ] **Step 1: 创建 `JwtProperties.java`**

```java
package app.clipflow.common.config;

import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.stereotype.Component;

@Component
@ConfigurationProperties(prefix = "clipflow.jwt")
public class JwtProperties {
    private String secret;
    private long expirationMs;

    public String getSecret() { return secret; }
    public void setSecret(String secret) { this.secret = secret; }
    public long getExpirationMs() { return expirationMs; }
    public void setExpirationMs(long expirationMs) { this.expirationMs = expirationMs; }
}
```

- [ ] **Step 2: 创建 `DeviceProperties.java`**

```java
package app.clipflow.common.config;

import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.stereotype.Component;

@Component
@ConfigurationProperties(prefix = "clipflow.device")
public class DeviceProperties {
    private int maxFree;
    private int maxPro;

    public int getMaxFree() { return maxFree; }
    public void setMaxFree(int maxFree) { this.maxFree = maxFree; }
    public int getMaxPro() { return maxPro; }
    public void setMaxPro(int maxPro) { this.maxPro = maxPro; }
}
```

- [ ] **Step 3: 创建 `JwtService.java`**

```java
package app.clipflow.security;

import app.clipflow.common.config.JwtProperties;
import io.jsonwebtoken.Claims;
import io.jsonwebtoken.Jwts;
import io.jsonwebtoken.security.Keys;
import org.springframework.stereotype.Service;

import javax.crypto.SecretKey;
import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.util.Date;
import java.util.UUID;

@Service
public class JwtService {

    private final SecretKey key;
    private final long expirationMs;

    public JwtService(JwtProperties props) {
        this.key = Keys.hmacShaKeyFor(props.getSecret().getBytes(StandardCharsets.UTF_8));
        this.expirationMs = props.getExpirationMs();
    }

    public String generate(UUID accountId, boolean isPro) {
        Instant now = Instant.now();
        return Jwts.builder()
                .subject(accountId.toString())
                .claim("pro", isPro)
                .issuedAt(Date.from(now))
                .expiration(Date.from(now.plusMillis(expirationMs)))
                .signWith(key)
                .compact();
    }

    public Claims parse(String token) {
        return Jwts.parser().verifyWith(key).build()
                .parseSignedClaims(token).getPayload();
    }

    public UUID extractAccountId(String token) {
        return UUID.fromString(parse(token).getSubject());
    }

    public boolean isValid(String token) {
        try {
            parse(token);
            return true;
        } catch (Exception e) {
            return false;
        }
    }

    public long getExpirationMs() { return expirationMs; }
}
```

- [ ] **Step 4: 写 `JwtService` 测试**

创建 `backend/src/test/java/app/clipflow/security/JwtServiceTest.java`：
```java
package app.clipflow.security;

import app.clipflow.common.config.JwtProperties;
import org.junit.jupiter.api.Test;

import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;

class JwtServiceTest {

    private JwtService jwtService() {
        JwtProperties props = new JwtProperties();
        props.setSecret("test-secret-must-be-at-least-32-characters-long");
        props.setExpirationMs(3600000L);
        return new JwtService(props);
    }

    @Test
    void generate_thenExtractAccountId_roundTrips() {
        UUID id = UUID.randomUUID();
        JwtService svc = jwtService();
        String token = svc.generate(id, false);
        assertThat(svc.extractAccountId(token)).isEqualTo(id);
    }

    @Test
    void isValid_withTamperedToken_returnsFalse() {
        JwtService svc = jwtService();
        String token = svc.generate(UUID.randomUUID(), false) + "x";
        assertThat(svc.isValid(token)).isFalse();
    }

    @Test
    void generate_proFlag_isEmbeddedInClaims() {
        JwtService svc = jwtService();
        String token = svc.generate(UUID.randomUUID(), true);
        assertThat(svc.parse(token).get("pro", Boolean.class)).isTrue();
    }
}
```

- [ ] **Step 5: 运行测试**

```bash
cd backend
JAVA_HOME=/Users/yanwenjie/.jdks/temurin-21 ./mvnw test -Dtest=JwtServiceTest
```
Expected: `Tests run: 3, Failures: 0, Errors: 0`

- [ ] **Step 6: Commit**

```bash
git add backend/src/main/java/app/clipflow/common/ backend/src/main/java/app/clipflow/security/JwtService.java backend/src/test/java/app/clipflow/security/
git commit -m "feat(backend): add jwt service and config properties"
```

---

## Task 4: 公共错误处理（RFC 7807）

**Files:**
- Create: `backend/src/main/java/app/clipflow/common/ApiException.java`
- Create: `backend/src/main/java/app/clipflow/common/GlobalExceptionHandler.java`

- [ ] **Step 1: 创建 `ApiException.java`**

```java
package app.clipflow.common;

import org.springframework.http.HttpStatus;

public class ApiException extends RuntimeException {
    private final HttpStatus status;
    private final String code;

    public ApiException(HttpStatus status, String code, String message) {
        super(message);
        this.status = status;
        this.code = code;
    }

    public HttpStatus getStatus() { return status; }
    public String getCode() { return code; }
}
```

- [ ] **Step 2: 创建 `GlobalExceptionHandler.java`**

```java
package app.clipflow.common;

import org.springframework.http.HttpStatus;
import org.springframework.http.ProblemDetail;
import org.springframework.web.bind.MethodArgumentNotValidException;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;

import java.net.URI;

@RestControllerAdvice
public class GlobalExceptionHandler {

    @ExceptionHandler(ApiException.class)
    public ProblemDetail handleApiException(ApiException ex) {
        ProblemDetail problem = ProblemDetail.forStatusAndDetail(ex.getStatus(), ex.getMessage());
        problem.setType(URI.create("https://clipflow.app/errors/" + ex.getCode()));
        problem.setProperty("code", ex.getCode());
        return problem;
    }

    @ExceptionHandler(MethodArgumentNotValidException.class)
    public ProblemDetail handleValidation(MethodArgumentNotValidException ex) {
        String msg = ex.getBindingResult().getFieldErrors().stream()
                .map(e -> e.getField() + ": " + e.getDefaultMessage())
                .findFirst().orElse("validation error");
        ProblemDetail problem = ProblemDetail.forStatusAndDetail(HttpStatus.BAD_REQUEST, msg);
        problem.setType(URI.create("https://clipflow.app/errors/validation_error"));
        problem.setProperty("code", "validation_error");
        return problem;
    }
}
```

- [ ] **Step 3: Commit**

```bash
git add backend/src/main/java/app/clipflow/common/
git commit -m "feat(backend): add rfc7807 global error handler"
```

---

## Task 5: 账号注册 API（TDD）

**Files:**
- Create: `backend/src/main/java/app/clipflow/account/Account.java`
- Create: `backend/src/main/java/app/clipflow/account/AccountRepository.java`
- Create: `backend/src/main/java/app/clipflow/account/RegisterRequest.java`
- Create: `backend/src/main/java/app/clipflow/account/AuthResponse.java`
- Create: `backend/src/main/java/app/clipflow/account/AccountService.java`
- Create: `backend/src/main/java/app/clipflow/account/AuthController.java`
- Create: `backend/src/test/java/app/clipflow/account/AuthControllerTest.java`

- [ ] **Step 1: 先写失败测试**

创建 `backend/src/test/java/app/clipflow/account/AuthControllerTest.java`：
```java
package app.clipflow.account;

import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.test.annotation.DirtiesContext;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;

import java.util.Map;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@DirtiesContext(classMode = DirtiesContext.ClassMode.AFTER_EACH_TEST_METHOD)
class AuthControllerTest {

    @Autowired MockMvc mockMvc;
    @Autowired ObjectMapper mapper;

    @Test
    void register_withValidData_returns200WithToken() throws Exception {
        var body = Map.of("email", "alice@test.com", "password", "secret123");
        mockMvc.perform(post("/api/v1/auth/register")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(mapper.writeValueAsString(body)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.token").isNotEmpty())
                .andExpect(jsonPath("$.expiresAt").isNotEmpty());
    }

    @Test
    void register_withDuplicateEmail_returns409() throws Exception {
        var body = Map.of("email", "bob@test.com", "password", "secret123");
        mockMvc.perform(post("/api/v1/auth/register")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(mapper.writeValueAsString(body)))
                .andExpect(status().isOk());

        mockMvc.perform(post("/api/v1/auth/register")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(mapper.writeValueAsString(body)))
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("email_taken"));
    }

    @Test
    void register_withBlankEmail_returns400() throws Exception {
        var body = Map.of("email", "", "password", "secret123");
        mockMvc.perform(post("/api/v1/auth/register")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(mapper.writeValueAsString(body)))
                .andExpect(status().isBadRequest());
    }
}
```

- [ ] **Step 2: 确认测试失败（类不存在）**

```bash
cd backend
JAVA_HOME=/Users/yanwenjie/.jdks/temurin-21 ./mvnw test -Dtest=AuthControllerTest
```
Expected: `COMPILATION ERROR` 或 `Tests run: 0 ... BUILD FAILURE`

- [ ] **Step 3: 创建 `Account.java`**

```java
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
```

- [ ] **Step 4: 创建 `AccountRepository.java`**

```java
package app.clipflow.account;

import org.springframework.data.jpa.repository.JpaRepository;
import java.util.Optional;
import java.util.UUID;

public interface AccountRepository extends JpaRepository<Account, UUID> {
    Optional<Account> findByEmail(String email);
    boolean existsByEmail(String email);
}
```

- [ ] **Step 5: 创建 `RegisterRequest.java` 和 `AuthResponse.java`**

```java
package app.clipflow.account;

import jakarta.validation.constraints.Email;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

public record RegisterRequest(
        @NotBlank @Email String email,
        @NotBlank @Size(min = 8) String password
) {}
```

```java
package app.clipflow.account;

import java.time.Instant;

public record AuthResponse(String token, Instant expiresAt) {}
```

- [ ] **Step 6: 创建 `AccountService.java`（仅注册）**

```java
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

    AuthResponse buildResponse(Account account) {
        String token = jwtService.generate(account.getId(), account.isPro());
        Instant expiresAt = Instant.now().plusMillis(jwtService.getExpirationMs());
        return new AuthResponse(token, expiresAt);
    }
}
```

- [ ] **Step 7: 创建 `AuthController.java`（仅注册）**

```java
package app.clipflow.account;

import jakarta.validation.Valid;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/v1/auth")
public class AuthController {

    private final AccountService service;

    public AuthController(AccountService service) {
        this.service = service;
    }

    @PostMapping("/register")
    public AuthResponse register(@Valid @RequestBody RegisterRequest req) {
        return service.register(req);
    }
}
```

- [ ] **Step 8: 运行测试，确认通过**

```bash
cd backend
JAVA_HOME=/Users/yanwenjie/.jdks/temurin-21 ./mvnw test -Dtest=AuthControllerTest
```
Expected: `Tests run: 3, Failures: 0, Errors: 0`

- [ ] **Step 9: Commit**

```bash
git add backend/src/main/java/app/clipflow/account/ backend/src/test/java/app/clipflow/account/
git commit -m "feat(backend): add account register api with tdd"
```

---

## Task 6: 账号登录 API（TDD）

**Files:**
- Modify: `backend/src/main/java/app/clipflow/account/AccountService.java`
- Modify: `backend/src/main/java/app/clipflow/account/AuthController.java`
- Create: `backend/src/main/java/app/clipflow/account/LoginRequest.java`
- Modify: `backend/src/test/java/app/clipflow/account/AuthControllerTest.java`

- [ ] **Step 1: 在 `AuthControllerTest` 末尾追加登录测试**

在 `AuthControllerTest.java` 类末尾追加：
```java
    @Test
    void login_withValidCredentials_returns200WithToken() throws Exception {
        var reg = Map.of("email", "carol@test.com", "password", "secret123");
        mockMvc.perform(post("/api/v1/auth/register")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(mapper.writeValueAsString(reg)))
                .andExpect(status().isOk());

        var login = Map.of("email", "carol@test.com", "password", "secret123");
        mockMvc.perform(post("/api/v1/auth/login")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(mapper.writeValueAsString(login)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.token").isNotEmpty());
    }

    @Test
    void login_withWrongPassword_returns401() throws Exception {
        var reg = Map.of("email", "dave@test.com", "password", "secret123");
        mockMvc.perform(post("/api/v1/auth/register")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(mapper.writeValueAsString(reg)))
                .andExpect(status().isOk());

        var login = Map.of("email", "dave@test.com", "password", "wrongpass");
        mockMvc.perform(post("/api/v1/auth/login")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(mapper.writeValueAsString(login)))
                .andExpect(status().isUnauthorized())
                .andExpect(jsonPath("$.code").value("invalid_credentials"));
    }
```

- [ ] **Step 2: 运行确认新测试失败**

```bash
cd backend
JAVA_HOME=/Users/yanwenjie/.jdks/temurin-21 ./mvnw test -Dtest=AuthControllerTest
```
Expected: `Tests run: 5, Failures: 2` (login 相关测试失败)

- [ ] **Step 3: 创建 `LoginRequest.java`**

```java
package app.clipflow.account;

import jakarta.validation.constraints.Email;
import jakarta.validation.constraints.NotBlank;

public record LoginRequest(
        @NotBlank @Email String email,
        @NotBlank String password
) {}
```

- [ ] **Step 4: 在 `AccountService` 追加 `login` 方法**

在 `AccountService.java` 末尾追加：
```java
    public AuthResponse login(LoginRequest req) {
        Account account = repo.findByEmail(req.email().toLowerCase().strip())
                .orElseThrow(() -> new ApiException(HttpStatus.UNAUTHORIZED, "invalid_credentials", "Invalid email or password"));
        if (!encoder.matches(req.password(), account.getPasswordHash())) {
            throw new ApiException(HttpStatus.UNAUTHORIZED, "invalid_credentials", "Invalid email or password");
        }
        return buildResponse(account);
    }
```

- [ ] **Step 5: 在 `AuthController` 追加登录端点**

在 `AuthController.java` 追加：
```java
    @PostMapping("/login")
    public AuthResponse login(@Valid @RequestBody LoginRequest req) {
        return service.login(req);
    }
```

- [ ] **Step 6: 运行全部测试，确认通过**

```bash
cd backend
JAVA_HOME=/Users/yanwenjie/.jdks/temurin-21 ./mvnw test -Dtest=AuthControllerTest
```
Expected: `Tests run: 5, Failures: 0, Errors: 0`

- [ ] **Step 7: Commit**

```bash
git add backend/src/main/java/app/clipflow/account/ backend/src/test/java/app/clipflow/account/
git commit -m "feat(backend): add account login api"
```

---

## Task 7: JWT 鉴权过滤器 + Security 配置

**Files:**
- Create: `backend/src/main/java/app/clipflow/security/JwtAuthFilter.java`
- Create: `backend/src/main/java/app/clipflow/common/config/SecurityConfig.java`

- [ ] **Step 1: 创建 `JwtAuthFilter.java`**

```java
package app.clipflow.security;

import io.jsonwebtoken.Claims;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;

import java.io.IOException;
import java.util.List;
import java.util.UUID;

@Component
public class JwtAuthFilter extends OncePerRequestFilter {

    private final JwtService jwtService;

    public JwtAuthFilter(JwtService jwtService) {
        this.jwtService = jwtService;
    }

    @Override
    protected void doFilterInternal(HttpServletRequest request,
                                    HttpServletResponse response,
                                    FilterChain chain) throws ServletException, IOException {
        String header = request.getHeader("Authorization");
        if (header != null && header.startsWith("Bearer ")) {
            String token = header.substring(7);
            if (jwtService.isValid(token)) {
                Claims claims = jwtService.parse(token);
                UUID accountId = UUID.fromString(claims.getSubject());
                var auth = new UsernamePasswordAuthenticationToken(accountId, null, List.of());
                SecurityContextHolder.getContext().setAuthentication(auth);
            }
        }
        chain.doFilter(request, response);
    }
}
```

- [ ] **Step 2: 创建 `SecurityConfig.java`**

```java
package app.clipflow.common.config;

import app.clipflow.security.JwtAuthFilter;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.annotation.web.configurers.AbstractHttpConfigurer;
import org.springframework.security.config.http.SessionCreationPolicy;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.security.web.SecurityFilterChain;
import org.springframework.security.web.authentication.UsernamePasswordAuthenticationFilter;

@Configuration
public class SecurityConfig {

    private final JwtAuthFilter jwtAuthFilter;

    public SecurityConfig(JwtAuthFilter jwtAuthFilter) {
        this.jwtAuthFilter = jwtAuthFilter;
    }

    @Bean
    public SecurityFilterChain filterChain(HttpSecurity http) throws Exception {
        return http
                .csrf(AbstractHttpConfigurer::disable)
                .sessionManagement(s -> s.sessionCreationPolicy(SessionCreationPolicy.STATELESS))
                .authorizeHttpRequests(auth -> auth
                        .requestMatchers("/api/v1/auth/**").permitAll()
                        .anyRequest().authenticated()
                )
                .addFilterBefore(jwtAuthFilter, UsernamePasswordAuthenticationFilter.class)
                .build();
    }

    @Bean
    public PasswordEncoder passwordEncoder() {
        return new BCryptPasswordEncoder();
    }
}
```

- [ ] **Step 3: 在 `AuthControllerTest` 追加安全规则测试**

在测试类末尾追加：
```java
    @Test
    void protectedEndpoint_withoutToken_returns403() throws Exception {
        mockMvc.perform(get("/api/v1/membership"))
                .andExpect(status().isForbidden());
    }
```
（需要在测试类顶部追加 `import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;`）

- [ ] **Step 4: 运行全部测试**

```bash
cd backend
JAVA_HOME=/Users/yanwenjie/.jdks/temurin-21 ./mvnw test -Dtest=AuthControllerTest
```
Expected: `Tests run: 6, Failures: 0, Errors: 0`

- [ ] **Step 5: Commit**

```bash
git add backend/src/main/java/app/clipflow/security/JwtAuthFilter.java backend/src/main/java/app/clipflow/common/config/SecurityConfig.java backend/src/test/java/app/clipflow/account/
git commit -m "feat(backend): add jwt auth filter and security config"
```

---

## Task 8: 设备 API（TDD）

**Files:**
- Create: `backend/src/main/java/app/clipflow/device/Device.java`
- Create: `backend/src/main/java/app/clipflow/device/DeviceRepository.java`
- Create: `backend/src/main/java/app/clipflow/device/DeviceRequest.java`
- Create: `backend/src/main/java/app/clipflow/device/DeviceService.java`
- Create: `backend/src/main/java/app/clipflow/device/DeviceController.java`
- Create: `backend/src/test/java/app/clipflow/device/DeviceControllerTest.java`

- [ ] **Step 1: 先写失败测试**

创建 `backend/src/test/java/app/clipflow/device/DeviceControllerTest.java`：
```java
package app.clipflow.device;

import app.clipflow.account.AccountRepository;
import app.clipflow.account.AccountService;
import app.clipflow.account.RegisterRequest;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.test.annotation.DirtiesContext;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;

import java.util.Map;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@DirtiesContext(classMode = DirtiesContext.ClassMode.AFTER_EACH_TEST_METHOD)
class DeviceControllerTest {

    @Autowired MockMvc mockMvc;
    @Autowired ObjectMapper mapper;
    @Autowired AccountService accountService;

    private String token;

    @BeforeEach
    void setUp() {
        token = accountService.register(new RegisterRequest("dev@test.com", "secret123")).token();
    }

    @Test
    void registerDevice_returns200WithDevice() throws Exception {
        var body = Map.of("name", "My Mac", "platform", "macos");
        mockMvc.perform(post("/api/v1/devices")
                        .header("Authorization", "Bearer " + token)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(mapper.writeValueAsString(body)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.id").isNotEmpty())
                .andExpect(jsonPath("$.name").value("My Mac"))
                .andExpect(jsonPath("$.platform").value("macos"));
    }

    @Test
    void listDevices_returnsRegisteredDevices() throws Exception {
        var body = Map.of("name", "My Mac", "platform", "macos");
        mockMvc.perform(post("/api/v1/devices")
                        .header("Authorization", "Bearer " + token)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(mapper.writeValueAsString(body)))
                .andExpect(status().isOk());

        mockMvc.perform(get("/api/v1/devices")
                        .header("Authorization", "Bearer " + token))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.length()").value(1))
                .andExpect(jsonPath("$[0].name").value("My Mac"));
    }

    @Test
    void registerDevice_beyondFreeLimit_returns403() throws Exception {
        for (int i = 1; i <= 3; i++) {
            var body = Map.of("name", "Device " + i, "platform", "macos");
            mockMvc.perform(post("/api/v1/devices")
                            .header("Authorization", "Bearer " + token)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(mapper.writeValueAsString(body)))
                    .andExpect(status().isOk());
        }
        var body = Map.of("name", "Device 4", "platform", "macos");
        mockMvc.perform(post("/api/v1/devices")
                        .header("Authorization", "Bearer " + token)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(mapper.writeValueAsString(body)))
                .andExpect(status().isForbidden())
                .andExpect(jsonPath("$.code").value("device_limit_reached"));
    }

    @Test
    void deleteDevice_removesDevice() throws Exception {
        var body = Map.of("name", "My Mac", "platform", "macos");
        String response = mockMvc.perform(post("/api/v1/devices")
                        .header("Authorization", "Bearer " + token)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(mapper.writeValueAsString(body)))
                .andReturn().getResponse().getContentAsString();

        String deviceId = mapper.readTree(response).get("id").asText();

        mockMvc.perform(delete("/api/v1/devices/" + deviceId)
                        .header("Authorization", "Bearer " + token))
                .andExpect(status().isNoContent());

        mockMvc.perform(get("/api/v1/devices")
                        .header("Authorization", "Bearer " + token))
                .andExpect(jsonPath("$.length()").value(0));
    }
}
```

- [ ] **Step 2: 运行确认失败**

```bash
cd backend
JAVA_HOME=/Users/yanwenjie/.jdks/temurin-21 ./mvnw test -Dtest=DeviceControllerTest
```
Expected: `COMPILATION ERROR`

- [ ] **Step 3: 创建 `Device.java`**

```java
package app.clipflow.device;

import jakarta.persistence.*;
import java.time.OffsetDateTime;
import java.util.UUID;

@Entity
@Table(name = "devices")
public class Device {

    @Id
    @GeneratedValue(strategy = GenerationType.UUID)
    private UUID id;

    @Column(name = "account_id", nullable = false)
    private UUID accountId;

    @Column(nullable = false)
    private String name;

    @Column(nullable = false)
    private String platform;

    @Column(name = "public_key")
    private String publicKey;

    @Column(name = "last_seen_at")
    private OffsetDateTime lastSeenAt;

    @Column(name = "created_at", nullable = false)
    private OffsetDateTime createdAt = OffsetDateTime.now();

    public UUID getId() { return id; }
    public UUID getAccountId() { return accountId; }
    public void setAccountId(UUID accountId) { this.accountId = accountId; }
    public String getName() { return name; }
    public void setName(String name) { this.name = name; }
    public String getPlatform() { return platform; }
    public void setPlatform(String platform) { this.platform = platform; }
    public String getPublicKey() { return publicKey; }
    public void setPublicKey(String publicKey) { this.publicKey = publicKey; }
    public OffsetDateTime getLastSeenAt() { return lastSeenAt; }
    public OffsetDateTime getCreatedAt() { return createdAt; }
}
```

- [ ] **Step 4: 创建 `DeviceRepository.java`**

```java
package app.clipflow.device;

import org.springframework.data.jpa.repository.JpaRepository;
import java.util.List;
import java.util.Optional;
import java.util.UUID;

public interface DeviceRepository extends JpaRepository<Device, UUID> {
    List<Device> findAllByAccountId(UUID accountId);
    long countByAccountId(UUID accountId);
    Optional<Device> findByIdAndAccountId(UUID id, UUID accountId);
}
```

- [ ] **Step 5: 创建 `DeviceRequest.java`**

```java
package app.clipflow.device;

import jakarta.validation.constraints.NotBlank;

public record DeviceRequest(
        @NotBlank String name,
        @NotBlank String platform,
        String publicKey
) {}
```

- [ ] **Step 6: 创建 `DeviceService.java`**

```java
package app.clipflow.device;

import app.clipflow.account.AccountRepository;
import app.clipflow.common.ApiException;
import app.clipflow.common.config.DeviceProperties;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;

import java.util.List;
import java.util.UUID;

@Service
public class DeviceService {

    private final DeviceRepository repo;
    private final AccountRepository accountRepo;
    private final DeviceProperties props;

    public DeviceService(DeviceRepository repo, AccountRepository accountRepo, DeviceProperties props) {
        this.repo = repo;
        this.accountRepo = accountRepo;
        this.props = props;
    }

    public Device register(UUID accountId, DeviceRequest req) {
        boolean isPro = accountRepo.findById(accountId)
                .map(a -> a.isPro()).orElse(false);
        int limit = isPro ? props.getMaxPro() : props.getMaxFree();
        if (repo.countByAccountId(accountId) >= limit) {
            throw new ApiException(HttpStatus.FORBIDDEN, "device_limit_reached",
                    "Device limit reached. Upgrade to Pro for more devices.");
        }
        Device device = new Device();
        device.setAccountId(accountId);
        device.setName(req.name());
        device.setPlatform(req.platform());
        device.setPublicKey(req.publicKey());
        return repo.save(device);
    }

    public List<Device> list(UUID accountId) {
        return repo.findAllByAccountId(accountId);
    }

    public void delete(UUID accountId, UUID deviceId) {
        Device device = repo.findByIdAndAccountId(deviceId, accountId)
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "device_not_found", "Device not found"));
        repo.delete(device);
    }
}
```

- [ ] **Step 7: 创建 `DeviceController.java`**

```java
package app.clipflow.device;

import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.util.List;
import java.util.UUID;

@RestController
@RequestMapping("/api/v1/devices")
public class DeviceController {

    private final DeviceService service;

    public DeviceController(DeviceService service) {
        this.service = service;
    }

    @PostMapping
    public Device register(@AuthenticationPrincipal UUID accountId,
                           @Valid @RequestBody DeviceRequest req) {
        return service.register(accountId, req);
    }

    @GetMapping
    public List<Device> list(@AuthenticationPrincipal UUID accountId) {
        return service.list(accountId);
    }

    @DeleteMapping("/{deviceId}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void delete(@AuthenticationPrincipal UUID accountId,
                       @PathVariable UUID deviceId) {
        service.delete(accountId, deviceId);
    }
}
```

- [ ] **Step 8: 运行测试确认通过**

```bash
cd backend
JAVA_HOME=/Users/yanwenjie/.jdks/temurin-21 ./mvnw test -Dtest=DeviceControllerTest
```
Expected: `Tests run: 4, Failures: 0, Errors: 0`

- [ ] **Step 9: Commit**

```bash
git add backend/src/main/java/app/clipflow/device/ backend/src/test/java/app/clipflow/device/
git commit -m "feat(backend): add device register/list/delete api with quota"
```

---

## Task 9: 会员信息 API（TDD）

**Files:**
- Create: `backend/src/main/java/app/clipflow/membership/MembershipResponse.java`
- Create: `backend/src/main/java/app/clipflow/membership/MembershipController.java`
- Create: `backend/src/test/java/app/clipflow/membership/MembershipControllerTest.java`

- [ ] **Step 1: 先写失败测试**

创建 `backend/src/test/java/app/clipflow/membership/MembershipControllerTest.java`：
```java
package app.clipflow.membership;

import app.clipflow.account.AccountService;
import app.clipflow.account.RegisterRequest;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.annotation.DirtiesContext;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@DirtiesContext(classMode = DirtiesContext.ClassMode.AFTER_EACH_TEST_METHOD)
class MembershipControllerTest {

    @Autowired MockMvc mockMvc;
    @Autowired AccountService accountService;

    @Test
    void getMembership_returnsFreeTier() throws Exception {
        String token = accountService.register(new RegisterRequest("mem@test.com", "secret123")).token();
        mockMvc.perform(get("/api/v1/membership")
                        .header("Authorization", "Bearer " + token))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.isPro").value(false))
                .andExpect(jsonPath("$.maxDevices").value(3));
    }

    @Test
    void getMembership_withoutAuth_returns403() throws Exception {
        mockMvc.perform(get("/api/v1/membership"))
                .andExpect(status().isForbidden());
    }
}
```

- [ ] **Step 2: 确认测试失败，然后创建 `MembershipResponse.java`**

```java
package app.clipflow.membership;

import java.time.OffsetDateTime;

public record MembershipResponse(boolean isPro, OffsetDateTime proExpiresAt, int maxDevices) {}
```

- [ ] **Step 3: 创建 `MembershipController.java`**

```java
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
```

- [ ] **Step 4: 运行测试确认通过**

```bash
cd backend
JAVA_HOME=/Users/yanwenjie/.jdks/temurin-21 ./mvnw test -Dtest=MembershipControllerTest
```
Expected: `Tests run: 2, Failures: 0, Errors: 0`

- [ ] **Step 5: Commit**

```bash
git add backend/src/main/java/app/clipflow/membership/ backend/src/test/java/app/clipflow/membership/
git commit -m "feat(backend): add membership info api"
```

---

## Task 10: 零知识密钥托管 API（TDD）

**Files:**
- Create: `backend/src/main/java/app/clipflow/escrow/GroupKeyEscrow.java`
- Create: `backend/src/main/java/app/clipflow/escrow/GroupKeyEscrowRepository.java`
- Create: `backend/src/main/java/app/clipflow/escrow/EscrowRequest.java`
- Create: `backend/src/main/java/app/clipflow/escrow/EscrowController.java`
- Create: `backend/src/test/java/app/clipflow/escrow/EscrowControllerTest.java`

- [ ] **Step 1: 先写失败测试**

创建 `backend/src/test/java/app/clipflow/escrow/EscrowControllerTest.java`：
```java
package app.clipflow.escrow;

import app.clipflow.account.AccountService;
import app.clipflow.account.RegisterRequest;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.test.annotation.DirtiesContext;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;

import java.util.Map;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@DirtiesContext(classMode = DirtiesContext.ClassMode.AFTER_EACH_TEST_METHOD)
class EscrowControllerTest {

    @Autowired MockMvc mockMvc;
    @Autowired ObjectMapper mapper;
    @Autowired AccountService accountService;

    private String token;

    @BeforeEach
    void setUp() {
        token = accountService.register(new RegisterRequest("escrow@test.com", "secret123")).token();
    }

    @Test
    void putGroupKey_thenGet_roundTrips() throws Exception {
        var body = Map.of("ciphertext", "base64encodedciphertext==", "salt", "base64salt==");
        mockMvc.perform(put("/api/v1/escrow/group-key")
                        .header("Authorization", "Bearer " + token)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(mapper.writeValueAsString(body)))
                .andExpect(status().isOk());

        mockMvc.perform(get("/api/v1/escrow/group-key")
                        .header("Authorization", "Bearer " + token))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.ciphertext").value("base64encodedciphertext=="))
                .andExpect(jsonPath("$.salt").value("base64salt=="));
    }

    @Test
    void getGroupKey_whenNoneSet_returns404() throws Exception {
        mockMvc.perform(get("/api/v1/escrow/group-key")
                        .header("Authorization", "Bearer " + token))
                .andExpect(status().isNotFound())
                .andExpect(jsonPath("$.code").value("escrow_not_found"));
    }
}
```

- [ ] **Step 2: 确认失败，然后创建 `GroupKeyEscrow.java`**

```java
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
```

- [ ] **Step 3: 创建 `GroupKeyEscrowRepository.java`**

```java
package app.clipflow.escrow;

import org.springframework.data.jpa.repository.JpaRepository;
import java.util.UUID;

public interface GroupKeyEscrowRepository extends JpaRepository<GroupKeyEscrow, UUID> {}
```

- [ ] **Step 4: 创建 `EscrowRequest.java`**

```java
package app.clipflow.escrow;

import jakarta.validation.constraints.NotBlank;

public record EscrowRequest(@NotBlank String ciphertext, @NotBlank String salt) {}
```

- [ ] **Step 5: 创建 `EscrowController.java`**

```java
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
```

- [ ] **Step 6: 运行测试确认通过**

```bash
cd backend
JAVA_HOME=/Users/yanwenjie/.jdks/temurin-21 ./mvnw test -Dtest=EscrowControllerTest
```
Expected: `Tests run: 2, Failures: 0, Errors: 0`

- [ ] **Step 7: Commit**

```bash
git add backend/src/main/java/app/clipflow/escrow/ backend/src/test/java/app/clipflow/escrow/
git commit -m "feat(backend): add zero-knowledge group key escrow api"
```

---

## Task 11: 全量测试 + Docker Compose

**Files:**
- Create: `backend/docker-compose.yml`

- [ ] **Step 1: 运行全部测试，全绿才继续**

```bash
cd backend
JAVA_HOME=/Users/yanwenjie/.jdks/temurin-21 ./mvnw test
```
Expected:
```
Tests run: 18+, Failures: 0, Errors: 0, Skipped: 0
BUILD SUCCESS
```

- [ ] **Step 2: 创建 `backend/docker-compose.yml`**

```yaml
version: '3.9'

services:
  db:
    image: postgres:16-alpine
    environment:
      POSTGRES_DB: clipflow
      POSTGRES_USER: clipflow
      POSTGRES_PASSWORD: clipflow
    ports:
      - "5432:5432"
    volumes:
      - pg_data:/var/lib/postgresql/data
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U clipflow"]
      interval: 5s
      timeout: 5s
      retries: 5

  adminer:
    image: adminer
    ports:
      - "8081:8080"
    depends_on:
      - db

  app:
    build: .
    ports:
      - "8080:8080"
    environment:
      SPRING_DATASOURCE_URL: jdbc:postgresql://db:5432/clipflow
      SPRING_DATASOURCE_USERNAME: clipflow
      SPRING_DATASOURCE_PASSWORD: clipflow
      JWT_SECRET: change-me-in-production-must-be-at-least-32-chars
    depends_on:
      db:
        condition: service_healthy
    profiles:
      - full

volumes:
  pg_data:
```

- [ ] **Step 3: 创建 `backend/Dockerfile`**

```dockerfile
FROM eclipse-temurin:21-jre-alpine
WORKDIR /app
COPY target/clipflow-backend-*.jar app.jar
EXPOSE 8080
ENTRYPOINT ["java", "-jar", "app.jar"]
```

- [ ] **Step 4: 启动数据库并做 smoke test**

```bash
cd backend
docker compose up -d db adminer

# 等待 postgres 就绪后，用真实 PG 验证 Flyway
JAVA_HOME=/Users/yanwenjie/.jdks/temurin-21 \
  SPRING_DATASOURCE_URL=jdbc:postgresql://localhost:5432/clipflow \
  SPRING_DATASOURCE_USERNAME=clipflow \
  SPRING_DATASOURCE_PASSWORD=clipflow \
  ./mvnw spring-boot:run &

sleep 15

# 验证注册接口
curl -s -X POST http://localhost:8080/api/v1/auth/register \
  -H "Content-Type: application/json" \
  -d '{"email":"smoke@test.com","password":"secret123"}' | jq .
```
Expected: `{"token":"eyJ...","expiresAt":"..."}`

```bash
# 停止应用和 docker
kill %1
docker compose down
```

- [ ] **Step 5: 最终 commit**

```bash
git add backend/docker-compose.yml backend/Dockerfile
git commit -m "feat(backend): add docker compose and dockerfile for local dev"
```

---

## Plan 1 完成检查

- [ ] 所有测试绿色：`JAVA_HOME=/Users/yanwenjie/.jdks/temurin-21 ./mvnw test` 全部通过
- [ ] Docker smoke test 成功（Flyway 在真实 PG 上跑通）
- [ ] API 端点：`POST /api/v1/auth/register`、`POST /api/v1/auth/login`、`GET/POST/DELETE /api/v1/devices`、`GET /api/v1/membership`、`PUT/GET /api/v1/escrow/group-key`
- [ ] 未登录访问 `/api/v1/membership` 返回 403
- [ ] 重复邮箱注册返回 409 + `code: email_taken`
- [ ] 超出设备配额返回 403 + `code: device_limit_reached`

---

## 后续计划

Plan 2 将在此基础上添加 WebSocket Relay（`/ws/relay`）、离线消息队列（`relay_messages` + `file_chunks` 表）和 FCM/APNs 推送通知接口，等 Plan 1 完全落地后再开。
