-- A wrong automatic match is worse than an open line, so the build stops above one wrong match in 500.
select * from {{ ref('headline') }} where wrong_rate > 0.002
