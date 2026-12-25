import { render } from "@testing-library/react";
import { StrictMode } from "react";
import { MemoryRouter } from "react-router";

import { App } from "../App";
import { AuthProvider } from "../auth/AuthContext";

export function renderApp(path = "/") {
  // StrictMode as in main.tsx: effects run twice, so the abort paths are exercised.
  return render(
    <StrictMode>
      <MemoryRouter initialEntries={[path]}>
        <AuthProvider>
          <App />
        </AuthProvider>
      </MemoryRouter>
    </StrictMode>,
  );
}
