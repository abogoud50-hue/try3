-- remove demo communities (ids starting dddd0001). Groups and members are removed by cascade.
delete from public.communities where id::text like 'dddd0001-%';
