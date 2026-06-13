package app.clipflow.relay;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import java.util.List;

@JsonIgnoreProperties(ignoreUnknown = true)
public class RelayFrame {

    private String type;      // clip | file_notify | presence
    private String from;      // filled by server (not trusted from client)
    private List<String> to;  // empty = broadcast to all other devices
    private String payload;   // AES-GCM base64 ciphertext
    private String clipId;
    private long ts;

    public RelayFrame() {}

    public String getType() { return type; }
    public void setType(String type) { this.type = type; }
    public String getFrom() { return from; }
    public void setFrom(String from) { this.from = from; }
    public List<String> getTo() { return to; }
    public void setTo(List<String> to) { this.to = to; }
    public String getPayload() { return payload; }
    public void setPayload(String payload) { this.payload = payload; }
    public String getClipId() { return clipId; }
    public void setClipId(String clipId) { this.clipId = clipId; }
    public long getTs() { return ts; }
    public void setTs(long ts) { this.ts = ts; }

    public boolean isBroadcast() {
        return to == null || to.isEmpty();
    }
}
