using System;
using System.Net;
using Autofac;
using Autofac.Extensions.DependencyInjection;
using Identity.Api.Messaging.Consumers;
using Identity.Api.Models;
using Identity.Api.Services;
using MassTransit;
using MassTransit.Util;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Hosting;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using StackExchange.Redis;
using System.Threading.Tasks;
using System.Threading;

namespace Identity.Api
{
    public class Startup
    {
        public Startup(IConfiguration configuration)
        {
            Configuration = configuration;
        }

        public IContainer ApplicationContainer { get; private set; }

        public IConfiguration Configuration { get; }

        public IServiceProvider ConfigureServices(IServiceCollection services)
        {
            Console.WriteLine($"[Startup] RedisHost = '{Configuration["RedisHost"]}'");
            Console.WriteLine($"[Startup] HostRabbitmq = '{Configuration["HostRabbitmq"]}'");

            services.AddMvc();

            services.AddSingleton(sp =>
            {
                Console.WriteLine("[Startup] Connecting to Redis at: " + Configuration["RedisHost"]);
                var configuration = new ConfigurationOptions { ResolveDns = true };
                configuration.EndPoints.Add(Configuration["RedisHost"]);
                return ConnectionMultiplexer.Connect(configuration);
            });

            services.AddTransient<IIdentityRepository, IdentityRepository>();
            var builder = new ContainerBuilder();

            builder.RegisterType<ApplicantAppliedEventConsumer>();

            builder.Register(context =>
            {
                var hostRabbit = Configuration["HostRabbitmq"];
                Console.WriteLine($"[Startup] Building bus, HostRabbitmq = '{hostRabbit}'");
                
                try
                {
                    var addresses = Dns.GetHostAddresses(hostRabbit);
                    Console.WriteLine($"[Startup] DNS for '{hostRabbit}':");
                    foreach (var addr in addresses)
                        Console.WriteLine($"  -> {addr}");
                }
                catch (Exception dnsEx)
                {
                    Console.WriteLine($"[Startup][ERROR] DNS resolution for '{hostRabbit}' failed: {dnsEx}");
                }

                var busControl = Bus.Factory.CreateUsingRabbitMq(cfg =>
                {
                    var uriString = $"rabbitmq://{hostRabbit}/";
                    Console.WriteLine($"[Startup] MassTransit RabbitMQ URI = '{uriString}'");

                    var host = cfg.Host(new Uri(uriString), h =>
                    {
                        Console.WriteLine("[Startup] Using credentials guest/guest");
                        h.Username("guest");
                        h.Password("guest");
                    });

                    cfg.ReceiveEndpoint(host, "dotnetgigs" + Guid.NewGuid().ToString(), e =>
                    {
                        Console.WriteLine("[Startup] Configuring ReceiveEndpoint");
                        e.LoadFrom(context);
                    });
                });

                return busControl;
            })
            .SingleInstance()
            .As<IBusControl>()
            .As<IBus>();

            builder.Populate(services);
            ApplicationContainer = builder.Build();
            return new AutofacServiceProvider(ApplicationContainer);
        }

        public async void Configure(IApplicationBuilder app, IHostingEnvironment env, IServiceProvider serviceProvider, IApplicationLifetime lifetime)
        {
            if (env.IsDevelopment())
            {
                app.UseDeveloperExceptionPage();
            }

            app.UseMvc();

            var identityRepository = serviceProvider.GetService<IIdentityRepository>();
            await identityRepository.UpdateUserAsync(new User { Id = "1", Email = "josh903902@gmail.com", Name = "Josh Dillinger" });

            var bus = ApplicationContainer.Resolve<IBusControl>();
            
            await Task.Run(async () =>
            {
                var maxRetries = 12;
                var retryDelay = TimeSpan.FromSeconds(3);

                for (int attempt = 1; attempt <= maxRetries; attempt++)
                {
                    try
                    {
                        Console.WriteLine($"[Startup] Starting MassTransit bus... (tentative {attempt}/{maxRetries})");
                        var busHandle = await bus.StartAsync();
                        Console.WriteLine("[Startup] MassTransit bus started successfully!");

                        lifetime.ApplicationStopping.Register(() =>
                        {
                            Console.WriteLine("[Startup] Stopping MassTransit bus...");
                            busHandle.Stop();
                            Console.WriteLine("[Startup] MassTransit bus stopped.");
                        });
                        return;
                    }
                    catch (Exception ex) when (attempt < maxRetries)
                    {
                        Console.WriteLine($"[Startup] Bus start failed (tentative {attempt}/{maxRetries}): {ex.Message}");
                        Console.WriteLine($"[Startup] Attente {retryDelay.TotalSeconds}s avant retry...");
                        await Task.Delay(retryDelay, lifetime.ApplicationStopping);
                    }
                    catch (Exception ex)
                    {
                        Console.WriteLine($"[Startup] ÉCHEC FINAL après {maxRetries} tentatives:");
                        Console.WriteLine(ex.ToString());
                        throw;
                    }
                }
            });
        }
    }
}
