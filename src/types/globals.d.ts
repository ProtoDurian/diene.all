declare module '*.css';

declare module '*.yaml' {
  const record: Record<string, unknown>;
  export default record;
}
