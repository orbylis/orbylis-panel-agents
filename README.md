# Wingpanel Coding Agents Indicator

Shows in the Orbylis Desktop panel while AI is on and a coding agent is installed. It lists each installed agent with
its usage limits (5-hour, weekly, monthly or per model, as its vendor reports them) and chooses the default agent and the model it runs with, the
same `org.orbylis.agent default-agent` setting AI Settings changes. The agents and limits come from
`orbylis-agent --installed --json` and `--usage --json`. The icon takes the warning color when a limit is 90% used or
an agent runs without asking.

Running sessions are read from the records `orbylis-agent` writes to `$XDG_RUNTIME_DIR/orbylis-agent/`: each is listed
with its folder and whether it runs without asking (and whether a snapshot was taken first), with a Stop button that
ends it. A record whose process is gone is removed.

    meson setup build && ninja -C build
