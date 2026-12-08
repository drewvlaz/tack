type ProxyContext = {
  request: Request;
  env: { API: { fetch(request: Request): Promise<Response> } };
};

export const onRequest = ({ request, env }: ProxyContext): Promise<Response> =>
  env.API.fetch(request);
