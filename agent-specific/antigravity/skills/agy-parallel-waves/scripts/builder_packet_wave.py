import os

worktree = os.path.abspath(args["worktree"])
contract_path = os.path.abspath(args["contract_path"])
packets = args["packets"]
model = args.get("model", "inherit")

packet_schema = {
    "type": "object",
    "properties": {
        "packet_id": {"type": "string"},
        "role": {"type": "string", "enum": ["coder", "contract-tester"]},
        "status": {"type": "string", "enum": ["success", "blocked", "needs-input", "failed"]},
        "files_changed": {"type": "array", "items": {"type": "string"}},
        "blockers": {"type": "array", "items": {"type": "string"}},
        "summary": {"type": "string"},
    },
    "required": ["packet_id", "role", "status", "files_changed", "blockers"],
}


def coder_prompt(pkt):
    files = ", ".join(pkt["impl_files"])
    return (
        f"Packet {pkt['id']} coder: {pkt.get('title', '')}\n"
        f"Working directory: {worktree}\n"
        f"Read ONLY the contract at {contract_path} and your assigned implementation files: {files}.\n"
        f"HARD BLINDNESS RULE: Never read, search, or modify any test files.\n"
        f"Implement packet {pkt['id']} in {worktree}, touching only your assigned files.\n"
        f"Return your structured summary with packet_id='{pkt['id']}' and role='coder'."
    )


def tester_prompt(pkt):
    files = ", ".join(pkt["test_files"])
    return (
        f"Packet {pkt['id']} contract-tester: {pkt.get('title', '')}\n"
        f"Working directory: {worktree}\n"
        f"Read ONLY the contract at {contract_path} and your assigned test files: {files}.\n"
        f"HARD BLINDNESS RULE: Never read or search implementation source files.\n"
        f"Write contract tests for packet {pkt['id']} in {worktree}, touching only your assigned test files.\n"
        f"Return your structured summary with packet_id='{pkt['id']}' and role='contract-tester'."
    )


jobs = []
for pkt in packets:
    jobs.append(("coder", pkt))
    jobs.append(("contract-tester", pkt))

phase(f"Builder packet wave ({len(packets)} packets, {len(jobs)} agents)")
results = await parallel(
    jobs,
    lambda job: agent(
        coder_prompt(job[1]) if job[0] == "coder" else tester_prompt(job[1]),
        schema=packet_schema,
        role=f"{job[1]['id']} {job[0]}",
        model=model,
        workspace="inherit",
    ),
)

for r in results:
    log(f"{r['packet_id']}/{r['role']}: {r['status']} ({len(r['files_changed'])} files)")

print({"worktree": worktree, "results": results})
