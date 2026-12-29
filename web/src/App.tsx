import { useState } from 'react';
import AppUI from './components/AppUI';
import AuthGate from './components/auth/AuthGate';
import Canvas from './components/Canvas/Canvas';
import ImportScreen from './components/Import/ImportScreen';
import InviteScreen from './components/Invite/InviteScreen';
import JoinScreen from './components/Invite/JoinScreen';
import Toaster from './components/Toaster';
import OnboardingTour from './components/Tutorial/OnboardingTour';

type Route =
  | { kind: 'board-invite'; token: string }
  | { kind: 'platform-invite'; token: string }
  | { kind: 'import' }
  | { kind: 'app' };

function decodeToken(raw: string): string | null {
  try {
    return decodeURIComponent(raw);
  } catch {
    return null;
  }
}

function parseRoute(pathname: string): Route {
  const boardMatch = pathname.match(/^\/i\/(.+?)\/?$/);
  if (boardMatch) {
    const token = decodeToken(boardMatch[1]);
    if (token) {
      return { kind: 'board-invite', token };
    }
  }

  const joinMatch = pathname.match(/^\/join\/(.+?)\/?$/);
  if (joinMatch) {
    const token = decodeToken(joinMatch[1]);
    if (token) {
      return { kind: 'platform-invite', token };
    }
  }

  if (/^\/import\/?$/.test(pathname)) {
    return { kind: 'import' };
  }

  return { kind: 'app' };
}

export default function App() {
  const [route, setRoute] = useState<Route>(() =>
    parseRoute(window.location.pathname),
  );

  function exitToApp() {
    window.history.replaceState(null, '', '/');
    setRoute({ kind: 'app' });
  }

  if (route.kind === 'board-invite') {
    return <InviteScreen token={route.token} onAccepted={exitToApp} />;
  }

  if (route.kind === 'platform-invite') {
    return <JoinScreen token={route.token} onDone={exitToApp} />;
  }

  if (route.kind === 'import') {
    return (
      <AuthGate>
        <ImportScreen />
      </AuthGate>
    );
  }

  return (
    <AuthGate>
      <div className="relative h-screen w-screen overflow-hidden">
        <Canvas />
        <AppUI />
        <Toaster />
        <OnboardingTour />
      </div>
    </AuthGate>
  );
}
