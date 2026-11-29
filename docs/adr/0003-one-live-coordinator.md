# One live voice session; Agents are Tool modules, not separate live agents

Each Session is a single Gemini Live conversation with one persona and about 20 Tools, grouped by Agent (Mandi, Hisaab, Crop doctor, Profile). An Agent is a code module that owns its Tools, prompt section, Cards and jobs. Heavy reasoning (photo Diagnosis) runs as a separate non-live model call inside a Tool. Hand-offs between live agents inside an audio stream are where real-time demos break (dead air, lost context, voice changes). The Feed still shows which Agent acted, so the multi-agent product experience is kept.

**Considered options:** ADK sub-agent transfer in live mode; agents-as-tools, each with its own LLM call per turn. Both add latency and failure modes on the hot path.
