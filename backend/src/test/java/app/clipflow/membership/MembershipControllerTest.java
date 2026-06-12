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
