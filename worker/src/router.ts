import { boardsRouter } from './routers/boards';
import { invitesRouter } from './routers/invites';
import {
  addFromPageProcedure,
  parseFromHtmlProcedure,
  parseUrlProcedure,
} from './routers/parser';
import { router } from './trpc/init';

export const appRouter = router({
  boards: boardsRouter,
  invites: invitesRouter,
  parseUrl: parseUrlProcedure,
  parseFromHtml: parseFromHtmlProcedure,
  addFromPage: addFromPageProcedure,
});

export type AppRouter = typeof appRouter;
