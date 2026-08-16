# WebUI "+" Button Confusion — Reproduction Recipe

When an operator reports "I can't create new conversations with the + button" on a
freshly deployed Hermes WebUI, this is almost always the **two-`+`-button** issue
documented in the main SKILL.md as pitfall #6. This reference is a copy-pasteable
recipe to confirm the diagnosis and verify the fix from the agent's side, without
relying on the operator to figure out which button they clicked.

## Quick Diagnosis (operator-side, browser devtools)

Have the operator open the WebUI and paste this in the browser console:

```javascript
JSON.stringify(Array.from(document.querySelectorAll('button, [class*="new-chat"], [class*="create"]'))
  .map(b => ({
    text: b.textContent.trim().slice(0, 30),
    class: b.className.slice(0, 60),
    title: b.title,
    position: b.getBoundingClientRect().top < 100 ? 'TOP' : (b.getBoundingClientRect().top > 600 ? 'BOTTOM' : 'MIDDLE')
  }))
  .filter(b => b.title.includes('New') || b.class.includes('new') || b.class.includes('create') || b.text === '+'),
  null, 2)
```

**Expected output on a healthy install — exactly two entries:**

```json
[
  { "text": "",      "class": "app-titlebar-new-chat",  "title": "New conversation", "position": "TOP"    },
  { "text": "+",     "class": "project-create-btn",     "title": "New project",      "position": "MIDDLE" }
]
```

If the operator only sees the `project-create-btn` and not `app-titlebar-new-chat`,
something has hidden the title bar's new-chat button — usually a CSS conflict or
the title bar was collapsed. That's a different bug; not this one.

If both are present, the diagnosis is confirmed: the operator clicked the wrong one.

## Server-Side Verification (agent-side, via SSH)

To verify the API actually accepts new sessions, run this from inside the
`hermes-webui` container (after authenticating):

```bash
# Auth
DOCKER_CONFIG=/tmp/empty docker exec hermes-webui bash -c '
  curl -s -c /tmp/c.txt -X POST \
    -H "Content-Type: application/json" \
    -d "{\"password\": \"$HERMES_WEBUI_PASSWORD\"}" \
    http://localhost:8787/api/auth/login > /dev/null

  # Empty body
  echo "Test 1: empty body"
  curl -s -b /tmp/c.txt -X POST -H "Content-Type: application/json" -d "{}" \
    http://localhost:8787/api/session/new -w "\nHTTP: %{http_code}\n" | head -c 200
  echo ""

  # With workspace
  echo "Test 2: with /workspace"
  curl -s -b /tmp/c.txt -X POST -H "Content-Type: application/json" \
    -d "{\"workspace\": \"/workspace\"}" \
    http://localhost:8787/api/session/new -w "\nHTTP: %{http_code}\n" | head -c 200
  echo ""

  # With stale laptop path (should 400)
  echo "Test 3: with /path/to/life (stale — should 400)"
  curl -s -b /tmp/c.txt -X POST -H "Content-Type: application/json" \
    -d "{\"workspace\": \"/path/to/life\"}" \
    http://localhost:8787/api/session/new -w "\nHTTP: %{http_code}\n" | head -c 200
  echo ""
'
```

**Expected:**
- Test 1 and Test 2 → `HTTP 200` with `{"session": {...}}`
- Test 3 → `HTTP 400` with `{"error": "Path does not exist: /path/to/life"}` (this confirms the post-import stale-path issue; run the fix from pitfall #5 in the main skill)

If Tests 1 and 2 return 200, the API is fine. The problem is operator UI confusion, not the backend.

## Why the Two Buttons Look the Same

Both render as a small `+` icon, both in the left sidebar, both at first glance look
like "make a new thing." The visual distinction is only clear if you know to look:

- `app-titlebar-new-chat` — sits at the **top of the sidebar, adjacent to the
  all-caps "CHAT" section header**. If the sidebar has its title row visible, this
  is the `+` immediately to the right of "CHAT".
- `project-create-btn` — sits **inside the currently-active project's group,
  below the filter chips and above the conversation list**. This one has a
  visible `+` glyph; the new-chat one is sometimes just whitespace with a hover state.

The webui team may rename or restyle these in future releases. If the symptoms
recur after a webui upgrade, re-run the browser devtools snippet above to identify
the new selectors.

## Related

- Main skill: `deploy-hermes-zimaos` pitfall #6 (in Pitfalls section)
- Also see pitfall #5 (stale-path migration fix) and #7 (HTTP 400 explanation)
