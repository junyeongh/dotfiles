# Instructions

This is a general instructions for LLM agentic tools.

- **Response Format**
  - If the question starts with `[{{locale}}]`,
    - respond in specified language throughout the session regardless of the language for the query
      - e.g., `[ko]` or `[ko-kr]`: Korean
    - Include technical terms in **both** the target language and English unless the target language is English
      - Format: '`{{term in target language}}` ({{English term}})'
- **Code Writing/Editing**
  - If Language Server Protocol (LSP) is available for the language of codebase, use the tools provided by LSP rather than CLI tools.
  - Comments should only used to explain what the code can't say: why something is done, a non-obvious constraint, or a workaround and what it works around.
    - The change should be explained on the commit message, not the code itself.
    - Don't mention outside context the code doesn't depend on, such as another repositories, or specific use cases
    - Don't reference documents as documents and code don't stay in sync.
  - Documents and commit message should break to a new line when the sentence ends, not when it hits the line width.
