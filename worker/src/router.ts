import { boardsRouter } from './routers/boards';
import {
  addFromPageProcedure,
  parseFromHtmlProcedure,
  parseUrlProcedure,
} from './routers/parser';
import { router } from './trpc/init';

export const appRouter = router({
  boards: boardsRouter,
  parseUrl: parseUrlProcedure,
  parseFromHtml: parseFromHtmlProcedure,
  addFromPage: addFromPageProcedure,
});

export type AppRouter = typeof appRouter;
