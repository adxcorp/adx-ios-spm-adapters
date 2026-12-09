//
//  ADXMintegralAdapter.m
//  ADXLibrary-Mintegral
//
//  Copyright © 2017 AD(X) Corp. All rights reserved.
//

#import "ADXMintegralAdapter.h"

#import <ADXLibrary/ADXGdprManager.h>
#import <MTGSDK/MTGSDK.h>

NSString *const ADXMintegralErrorDomain = @"com.adx.sdk.mediation.mintegral";

@implementation ADXMintegralAdapter

+ (NSString *)adapterVersion {
    return [NSString stringWithFormat:@"%@.0", self.networkSdkVersion];
}

+ (NSString *)networkSdkVersion {
    return [MTGSDK sdkVersion];
}

+ (void)initializeSdkWithConfiguration:(nullable NSDictionary *)configuration
                     completionHandler:(nullable ADXMediationAdapterCompletionHandler)completionHandler {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self initializeSdkWithConfiguration:configuration completionHandler:completionHandler];
        });
        return;
    }

    NSString *appId = configuration[@"app_id"];
    NSString *appKey = configuration[@"app_key"];
    if (![appId isKindOfClass:NSString.class] || !appId.length ||
        ![appKey isKindOfClass:NSString.class] || !appKey.length) {
        NSError *error = [NSError errorWithDomain:ADXMintegralErrorDomain
                                             code:ADXAdErrorSdkNotInitialize
                                      description:@"Mintegral requires app_id and app_key."];
        if (completionHandler) {
            completionHandler(NO, error);
        }
        return;
    }

    // Both formats share one SDK initialization. Access these values on the main thread.
    static NSString *initializingAppId;
    static NSString *initializingAppKey;
    static BOOL initialized;
    static NSMutableArray<ADXMediationAdapterCompletionHandler> *pendingHandlers;
    if (initializingAppId &&
        (![initializingAppId isEqualToString:appId] || ![initializingAppKey isEqualToString:appKey])) {
        NSError *error = [NSError errorWithDomain:ADXMintegralErrorDomain
                                             code:ADXAdErrorSdkNotInitialize
                                      description:@"Mintegral SDK already uses different app credentials."];
        if (completionHandler) {
            completionHandler(NO, error);
        }
        return;
    }

    if (initialized) {
        if (completionHandler) {
            completionHandler(YES, nil);
        }
        return;
    }
    if (pendingHandlers) {
        if (completionHandler) {
            [pendingHandlers addObject:[completionHandler copy]];
        }
        return;
    }

    initializingAppId = [appId copy];
    initializingAppKey = [appKey copy];
    pendingHandlers = [NSMutableArray array];
    if (completionHandler) {
        [pendingHandlers addObject:[completionHandler copy]];
    }

    MTGSDK *sdk = [MTGSDK sharedInstance];
    ADXConsentState consentState = [ADXGdprManager sharedInstance].consentState;
    if (consentState == ADXConsentStateConfirm || consentState == ADXConsentStateDenied) {
        sdk.consentStatus = consentState == ADXConsentStateConfirm;
    }

    [sdk initializeWithAppID:appId ApiKey:appKey completionHandler:^(BOOL success, NSError * _Nullable error) {
        initialized = success && error == nil;
        if (initialized) {
            ADXLogInfo(@"Mintegral SDK (v%@) initialized successfully.", self.networkSdkVersion);
        } else {
            initializingAppId = nil;
            initializingAppKey = nil;
        }

        NSArray<ADXMediationAdapterCompletionHandler> *handlers = pendingHandlers;
        pendingHandlers = nil;
        BOOL didInitialize = initialized;
        for (ADXMediationAdapterCompletionHandler handler in handlers) {
            handler(didInitialize, error);
        }
    }];
}

@end
