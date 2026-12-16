import os

skill_path = os.path.expanduser(args["skill_path"])
committee_dir = os.path.abspath(args["committee_dir"])
brief = args["brief"]
count = int(args.get("count", 3))
model = args.get("model", "pro")

os.makedirs(committee_dir, exist_ok=True)

envelope_schema = {
    "type": "object",
    "properties": {
        "member": {"type": "integer"},
        "status": {"type": "string", "enum": ["success", "blocked", "needs-input", "failed"]},
        "artifacts": {"type": "array", "items": {"type": "string"}},
        "next": {"type": "string"},
        "blockers": {"type": "array", "items": {"type": "string"}},
        "summary": {"type": "string"},
    },
    "required": ["member", "status", "artifacts", "next", "blockers"],
}


def build_prompt(n):
    claim_file = os.path.join(committee_dir, f"claims-c{n}.md")
    return (
        f"Committee member c{n} (cold pass)\n"
        f"Read and follow {skill_path}.\n"
        f"Work independently; do NOT read other claims-c*.md files in {committee_dir}.\n"
        f"Write your findings to {claim_file}.\n"
        f"Brief:\n{brief}\n"
        f"Finish by returning the envelope with member={n} and artifacts=['{claim_file}']."
    )


phase(f"Committee fan-out ({count} members)")
results = await parallel(
    list(range(1, count + 1)),
    lambda n: agent(
        build_prompt(n),
        schema=envelope_schema,
        role=f"Committee c{n}",
        model=model,
        workspace="inherit",
    ),
)

for r in results:
    log(f"c{r['member']}: {r['status']} -> {r['artifacts']} (next={r['next']})")

print({"committee_dir": committee_dir, "results": results})
