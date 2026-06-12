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
