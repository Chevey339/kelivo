// Example Kelivo plugin. Uses only the host bridge:
// kelivo.storage.{get,set,delete} and kelivo.http.fetch.
globalThis.exports = {
  tools: {
    async greet(args, config) {
      const prefix = config && config.prefix ? config.prefix : 'Hello';
      const last = await kelivo.storage.get('last');
      await kelivo.storage.set('last', args.who);
      console.log('greeted', args.who);
      return {
        message: prefix + ', ' + args.who + '!',
        previouslyGreeted: last || null,
      };
    },
  },
};
